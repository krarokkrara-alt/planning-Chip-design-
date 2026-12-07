param([ValidateRange(3,101)][int]$Repetitions = 31)

Add-Type -TypeDefinition @'
using System;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Globalization;
using System.Collections.Generic;

public static class PukWaveformOracle
{
    private struct Edge
    {
        public long Tick;
        public byte Channel;
        public bool Rising;
        public Edge(long tick, byte channel, bool rising) { Tick = tick; Channel = channel; Rising = rising; }
    }

    private sealed class Capture
    {
        public string Clock = "bench-clock-1";
        public string Source = "PUK synthetic fixture v2";
        public ulong Epoch = 14;
        public int NsPerTick = 1000;
        public Edge[] Edges;
    }

    private static void Require(bool value, string message)
    {
        if (!value) throw new InvalidDataException(message);
    }

    private static long Distance(long a, long b) { return a >= b ? a - b : b - a; }

    private static string Compare(Capture expected, Capture observed, long edgeTolerance, long widthTolerance, long tieTolerance)
    {
        if (expected.Clock != observed.Clock || expected.Epoch != observed.Epoch || expected.NsPerTick != observed.NsPerTick)
            return "timebase";
        if (expected.Edges.Length != observed.Edges.Length) return "count";
        var next = new int[2];
        var lastObserved = new long[] { -1, -1 };
        var riseExpected = new long[] { -1, -1 };
        var riseObserved = new long[] { -1, -1 };
        long previousExpectedTick = -1;
        long previousGlobal = -1;
        foreach (Edge actual in observed.Edges)
        {
            if (actual.Channel >= next.Length || actual.Tick < previousGlobal || actual.Tick < 0) return "invalid";
            previousGlobal = actual.Tick;
        }
        // Match per channel so a near-simultaneous cross-channel reorder can be
        // judged by the tie rule, rather than failing an array-position match.
        var matchedTicks = new long[expected.Edges.Length];
        var requiredTicks = new long[] { -1, -1 };
        int requiredIndex = 0;
        for (int wantedIndex = 0; wantedIndex < expected.Edges.Length; wantedIndex++)
        {
            Edge wanted = expected.Edges[wantedIndex];
            int channel = wanted.Channel;
            if (channel >= next.Length || wanted.Tick < 0 || wanted.Tick < previousExpectedTick) return "invalid";
            int index = next[channel];
            while (index < observed.Edges.Length && observed.Edges[index].Channel != channel) index++;
            if (index == observed.Edges.Length) return "channel-count";
            Edge actual = observed.Edges[index];
            next[channel] = index + 1;
            if (wanted.Rising != actual.Rising) return "polarity";
            if (Distance(wanted.Tick, actual.Tick) > edgeTolerance) return "edge";
            if (wanted.Rising)
            {
                if (riseExpected[channel] >= 0) return "invalid";
                riseExpected[channel] = wanted.Tick;
                riseObserved[channel] = actual.Tick;
            }
            else
            {
                if (riseExpected[channel] < 0 || actual.Tick <= riseObserved[channel] || wanted.Tick <= riseExpected[channel]) return "invalid";
                if (Distance(wanted.Tick - riseExpected[channel], actual.Tick - riseObserved[channel]) > widthTolerance) return "width";
                riseExpected[channel] = riseObserved[channel] = -1;
            }
            int other = 1 - channel;
            while (requiredIndex < wantedIndex && wanted.Tick - expected.Edges[requiredIndex].Tick > tieTolerance)
            {
                requiredTicks[expected.Edges[requiredIndex].Channel] = matchedTicks[requiredIndex];
                requiredIndex++;
            }
            if (actual.Tick < requiredTicks[other]) return "cross-channel order";
            if (actual.Tick < lastObserved[channel]) return "invalid";
            matchedTicks[wantedIndex] = actual.Tick;
            previousExpectedTick = wanted.Tick;
            lastObserved[channel] = actual.Tick;
        }
        return riseExpected[0] >= 0 || riseExpected[1] >= 0 ? "truncated pulse" : "ok";
    }

    private static Capture Fixture(params Edge[] edges) { return new Capture { Edges = edges }; }

    private static void Verify()
    {
        var expected = Fixture(new Edge(10,0,true), new Edge(12,1,true), new Edge(30,0,false), new Edge(32,1,false));
        var width = Fixture(new Edge(8,0,true), new Edge(12,1,true), new Edge(32,0,false), new Edge(33,1,false));
        Require(Compare(expected, width, 2, 2, 0) == "width", "Width-only change should fail.");
        var flipped = Fixture(new Edge(10,0,true), new Edge(12,1,true), new Edge(30,0,true), new Edge(32,1,false));
        Require(Compare(expected, flipped, 2, 2, 0) == "polarity", "Polarity should fail.");
        var reordered = Fixture(new Edge(10,1,true), new Edge(12,0,true), new Edge(30,1,false), new Edge(32,0,false));
        Require(Compare(expected, reordered, 2, 2, 0) == "cross-channel order", "Order should fail.");
        Require(Compare(expected, reordered, 2, 2, 2) == "ok", "A declared near-tie should pass.");
        var sameTick = Fixture(new Edge(11,1,true), new Edge(11,0,true), new Edge(30,0,false), new Edge(32,1,false));
        Require(Compare(expected, sameTick, 2, 2, 0) == "ok", "Same-tick cross-channel ordering is unobservable.");
        var badEpoch = Fixture(expected.Edges);
        badEpoch.Epoch++;
        Require(Compare(expected, badEpoch, 2, 2, 0) == "timebase", "Epoch mismatch should fail.");
        badEpoch.Epoch--;
        badEpoch.NsPerTick *= 10;
        Require(Compare(expected, badEpoch, 2, 2, 0) == "timebase", "Unit mismatch should fail.");
        var unclosed = Fixture(new Edge(10,0,true));
        Require(Compare(unclosed, unclosed, 2, 2, 0) == "truncated pulse", "Unclosed pulse should fail.");
        var binary = ReadBinary(WriteBinary(expected));
        var csv = ReadCsv(WriteCsv(expected));
        Require(binary.Source == expected.Source && csv.Source == expected.Source && Compare(binary, csv, 0, 0, 0) == "ok", "Formats must preserve the same record and provenance values.");
    }

    private static byte[] WriteBinary(Capture capture)
    {
        using (var stream = new MemoryStream())
        using (var writer = new BinaryWriter(stream, Encoding.UTF8))
        {
            writer.Write(0x324B5550); // PUK2, little endian
            writer.Write(capture.Clock);
            writer.Write(capture.Source);
            writer.Write(capture.Epoch);
            writer.Write(capture.NsPerTick);
            writer.Write(capture.Edges.Length);
            foreach (Edge edge in capture.Edges)
            {
                writer.Write(edge.Tick);
                writer.Write(edge.Channel);
                writer.Write(edge.Rising);
            }
            writer.Flush();
            return stream.ToArray();
        }
    }

    private static Capture ReadBinary(byte[] bytes)
    {
        using (var stream = new MemoryStream(bytes))
        using (var reader = new BinaryReader(stream, Encoding.UTF8))
        {
            Require(reader.ReadInt32() == 0x324B5550, "Invalid binary version.");
            var capture = new Capture { Clock = reader.ReadString(), Source = reader.ReadString(), Epoch = reader.ReadUInt64(), NsPerTick = reader.ReadInt32() };
            int count = reader.ReadInt32();
            Require(count >= 0 && stream.Length - stream.Position == 10L * count, "Invalid binary length.");
            capture.Edges = new Edge[count];
            for (int i = 0; i < count; i++) capture.Edges[i] = new Edge(reader.ReadInt64(), reader.ReadByte(), reader.ReadBoolean());
            return capture;
        }
    }

    private static byte[] WriteCsv(Capture capture)
    {
        var text = new StringBuilder();
        text.Append("PUK2,").Append(capture.Clock).Append(',').Append(capture.Source).Append(',').Append(capture.Epoch).Append(',').Append(capture.NsPerTick).Append(',').Append(capture.Edges.Length).Append('\n');
        foreach (Edge edge in capture.Edges)
            text.Append(edge.Tick).Append(',').Append(edge.Channel).Append(',').Append(edge.Rising ? '1' : '0').Append('\n');
        return Encoding.UTF8.GetBytes(text.ToString());
    }

    private static Capture ReadCsv(byte[] bytes)
    {
        using (var stream = new MemoryStream(bytes))
        using (var reader = new StreamReader(stream, Encoding.UTF8))
        {
            string[] header = reader.ReadLine().Split(',');
            Require(header.Length == 6 && header[0] == "PUK2", "Invalid CSV version.");
            var capture = new Capture { Clock = header[1], Source = header[2], Epoch = ulong.Parse(header[3], CultureInfo.InvariantCulture), NsPerTick = int.Parse(header[4], CultureInfo.InvariantCulture) };
            capture.Edges = new Edge[int.Parse(header[5], CultureInfo.InvariantCulture)];
            for (int i = 0; i < capture.Edges.Length; i++)
            {
                string line = reader.ReadLine();
                Require(line != null && line.Length >= 5 && line[line.Length - 4] == ',' && line[line.Length - 2] == ',', "Invalid CSV record.");
                char channel = line[line.Length - 3];
                char rising = line[line.Length - 1];
                Require((channel == '0' || channel == '1') && (rising == '0' || rising == '1'), "Invalid edge symbol.");
                capture.Edges[i] = new Edge(long.Parse(line.AsSpan(0, line.Length - 4), CultureInfo.InvariantCulture), (byte)(channel - '0'), rising == '1');
            }
            Require(reader.ReadLine() == null, "Unexpected trailing record.");
            return capture;
        }
    }

    public static void Run(int repetitions)
    {
        Verify();
        Console.WriteLine("Verified polarity, width, exact tie, near-tie and strict order, provenance roundtrip, epoch, scale, truncation.");
        Console.WriteLine("format,edges,bytes,median_ms,p95_ms");
        foreach (int pulses in new[] { 128, 4096, 65536 })
        {
            var edges = new List<Edge>(pulses * 4);
            for (int i = 0; i < pulses; i++)
            {
                long tick = 100L * i;
                edges.Add(new Edge(tick, 0, true));
                edges.Add(new Edge(tick + 2, 1, true));
                edges.Add(new Edge(tick + 25, 0, false));
                edges.Add(new Edge(tick + 45, 1, false));
            }
            Capture input = Fixture(edges.ToArray());
            foreach (bool csv in new[] { true, false })
            {
                byte[] bytes = csv ? WriteCsv(input) : WriteBinary(input);
                var samples = new double[repetitions];
                for (int round = -4; round < repetitions; round++)
                {
                    long before = Stopwatch.GetTimestamp();
                    Capture decoded = csv ? ReadCsv(bytes) : ReadBinary(bytes);
                    long elapsed = Stopwatch.GetTimestamp() - before;
                    Require(decoded.Edges.Length == input.Edges.Length && decoded.Edges[decoded.Edges.Length - 1].Tick == input.Edges[input.Edges.Length - 1].Tick, "Decode failed.");
                    if (round >= 0) samples[round] = elapsed * 1e3 / Stopwatch.Frequency;
                }
                Array.Sort(samples);
                Console.WriteLine(FormattableString.Invariant($"{(csv ? "CSV" : "binary")},{input.Edges.Length},{bytes.Length},{samples[repetitions / 2]:F6},{samples[(int)Math.Ceiling(repetitions * 0.95) - 1]:F6}"));
            }
        }
    }
}
'@

[PukWaveformOracle]::Run($Repetitions)
