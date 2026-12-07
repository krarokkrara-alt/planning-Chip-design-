[CmdletBinding()]
param([int]$Repetitions = 21)

if ($Repetitions -lt 3) { throw 'Use at least three repetitions.' }

Add-Type -TypeDefinition @'
using System;
using System.Diagnostics;
using System.IO;
using System.Text;

public static class PukCpuOracle
{
    private sealed class Trace
    {
        public int[] Crank;
        public int[] Cam;
    }

    // One synthetic 720-degree cycle, in integer microseconds. There is one
    // stored CKP rising edge per present slot and one CMP rising edge per cycle.
    private static Trace BuildTrace(int slots, int[] omitted, int pitchUs, int camUs)
    {
        var excluded = new bool[slots];
        foreach (int slot in omitted) excluded[slot] = true;
        var trace = new Trace { Crank = new int[2 * (slots - omitted.Length)], Cam = new[] { camUs } };
        int index = 0;
        for (int slot = 0; slot < slots * 2; slot++)
            if (!excluded[slot % slots]) trace.Crank[index++] = slot * pitchUs;
        return trace;
    }

    private static int Check(Trace reference, Trace candidate, int toleranceUs)
    {
        if (reference.Crank.Length != candidate.Crank.Length || reference.Cam.Length != candidate.Cam.Length)
            return 1;
        for (int i = 0; i < reference.Crank.Length; i++)
            if (Math.Abs(reference.Crank[i] - candidate.Crank[i]) > toleranceUs)
                return 2;
        for (int i = 0; i < reference.Cam.Length; i++)
            if (Math.Abs(reference.Cam[i] - candidate.Cam[i]) > toleranceUs)
                return 3;
        return 0;
    }

    private static int[] GapHistogram(Trace trace, int cycleUs, int pitchUs)
    {
        var counts = new int[cycleUs / pitchUs + 1];
        for (int i = 0; i < trace.Crank.Length; i++)
        {
            int next = i + 1 == trace.Crank.Length ? cycleUs + trace.Crank[0] : trace.Crank[i + 1];
            int gap = next - trace.Crank[i];
            if (gap <= 0 || gap % pitchUs != 0) throw new Exception("Invalid crank gap.");
            counts[gap / pitchUs]++;
        }
        return counts;
    }

    private static void Require(bool condition, string message)
    {
        if (!condition) throw new Exception(message);
    }

    private static void Verify()
    {
        Trace a = BuildTrace(36, new[] { 34, 35 }, 125, 13);
        Trace b = BuildTrace(60, new[] { 58, 59 }, 125, 13);
        Trace c = BuildTrace(24, new[] { 4, 5, 11, 12, 22, 23 }, 125, 13);
        int[] gapsA = GapHistogram(a, 9000, 125);
        int[] gapsB = GapHistogram(b, 15000, 125);
        int[] gapsC = GapHistogram(c, 6000, 125);
        Require(a.Crank.Length == 68 && a.Crank[34] == 4500 && gapsA[3] == 2, "36-2 failed.");
        Require(b.Crank.Length == 116 && b.Crank[58] == 7500 && gapsB[3] == 2, "60-2 failed.");
        Require(c.Crank.Length == 36 && c.Crank[4] == 750 && gapsC[3] == 6 && gapsC[1] == 30, "Multi-gap failed.");
        Require(Check(a, a, 0) == 0 && Check(a, b, 0) == 1, "Count check failed.");
        Require(Check(a, BuildTrace(36, new[] { 33, 35 }, 125, 13), 0) == 2, "Crank phase check failed.");
        Require(Check(a, BuildTrace(36, new[] { 34, 35 }, 125, 16), 2) == 3, "CMP mismatch failed.");
        Require(Check(a, BuildTrace(36, new[] { 34, 35 }, 125, 15), 2) == 0, "CMP tolerance failed.");
    }

    public static void Run(int repetitions)
    {
        Verify();
        Console.WriteLine("Oracle checks passed: 36-2, 60-2, synthetic 24-slot multi-gap, count, crank phase, CMP tolerance.");
        int[] sizes = { 1, 16, 256, 4096 };
        int[] slots = { 36, 60, 24 };
        int[][] omitted = { new[] { 34, 35 }, new[] { 58, 59 }, new[] { 4, 5, 11, 12, 22, 23 } };
        Console.WriteLine("mode,batch,edges_per_batch,grouped_batches,median_us,p95_us");
        foreach (bool rebuild in new[] { false, true })
        foreach (int size in sizes)
        {
            var references = new Trace[size];
            var candidates = new Trace[size];
            int edges = 0;
            for (int i = 0; i < size; i++)
            {
                int family = i % slots.Length;
                int pitch = 125 + i % 37;
                references[i] = BuildTrace(slots[family], omitted[family], pitch, pitch / 2);
                candidates[i] = BuildTrace(slots[family], omitted[family], pitch, pitch / 2 + i % 4);
                edges += references[i].Crank.Length + references[i].Cam.Length;
            }
            int groups = Math.Max(1, 4096 / size);
            var samples = new double[repetitions];
            int expectedPerBatch = size / 4;
            for (int round = -5; round < repetitions; round++)
            {
                int mismatches = 0;
                long before = Stopwatch.GetTimestamp();
                for (int g = 0; g < groups; g++)
                for (int i = 0; i < size; i++)
                {
                    Trace candidate = candidates[i];
                    if (rebuild)
                    {
                        int family = i % slots.Length;
                        int pitch = 125 + i % 37;
                        candidate = BuildTrace(slots[family], omitted[family], pitch, pitch / 2 + i % 4);
                    }
                    if (Check(references[i], candidate, 2) != 0) mismatches++;
                }
                long elapsed = Stopwatch.GetTimestamp() - before;
                Require(mismatches == expectedPerBatch * groups, "Unexpected benchmark mismatch count.");
                if (round >= 0) samples[round] = (elapsed * 1e6 / Stopwatch.Frequency) / groups;
            }
            Array.Sort(samples);
            double median = samples[samples.Length / 2];
            double p95 = samples[(int)Math.Ceiling(samples.Length * 0.95) - 1];
            Console.WriteLine(FormattableString.Invariant($"{(rebuild ? "generate+compare" : "compare")},{size},{edges},{groups},{median:F3},{p95:F3}"));
        }
    }

    private static Trace ReadCsv(string csv)
    {
        using (var reader = new StringReader(csv))
        {
            Require(reader.ReadLine() == "channel,t_us", "Invalid CSV header.");
            var crank = new System.Collections.Generic.List<int>();
            var cam = new System.Collections.Generic.List<int>();
            string line;
            while ((line = reader.ReadLine()) != null)
            {
                Require(line.Length > 2 && line[1] == ',', "Invalid CSV record.");
                int tick = int.Parse(line.AsSpan(2), System.Globalization.CultureInfo.InvariantCulture);
                if (line[0] == 'K') crank.Add(tick);
                else if (line[0] == 'M') cam.Add(tick);
                else throw new Exception("Invalid channel.");
            }
            return new Trace { Crank = crank.ToArray(), Cam = cam.ToArray() };
        }
    }

    private static Trace BuildCapture(int i)
    {
        int pitch = 125 + (i % 37);
        int slots = i % 3 == 0 ? 36 : i % 3 == 1 ? 60 : 24;
        int[] omitted = i % 3 == 2 ? new[] { 4, 5, 11, 12, 22, 23 } : new[] { slots - 2, slots - 1 };
        Trace cycle = BuildTrace(slots, omitted, pitch, pitch / 2);
        int cycles = 1 + (i % 7);
        var reference = new Trace { Crank = new int[cycle.Crank.Length * cycles], Cam = new int[cycles] };
        for (int c = 0; c < cycles; c++)
        {
            int offset = c * slots * 2 * pitch;
            for (int k = 0; k < cycle.Crank.Length; k++)
                reference.Crank[c * cycle.Crank.Length + k] = offset + cycle.Crank[k];
            reference.Cam[c] = offset + cycle.Cam[0];
        }
        return reference;
    }

    private static string SerializeObserved(Trace reference, int caseNumber)
    {
        var csv = new StringBuilder("channel,t_us\n");
        int crankCount = reference.Crank.Length - (caseNumber % 8 == 3 ? 1 : 0);
        for (int i = 0; i < crankCount; i++)
        {
            int jitter = (i + caseNumber) % 5 - 2;
            int lateOffset = i == crankCount - 1 && caseNumber % 8 == 2 ? 5 : 0;
            csv.Append("K,").Append(Math.Max(0, reference.Crank[i] + jitter + lateOffset)).Append('\n');
        }
        for (int i = 0; i < reference.Cam.Length; i++)
        {
            int lateOffset = i == reference.Cam.Length - 1 && caseNumber % 8 == 1 ? 5 : 0;
            csv.Append("M,").Append(reference.Cam[i] + (i + caseNumber) % 3 - 1 + lateOffset).Append('\n');
        }
        return csv.ToString();
    }

    public static void RunSerialized(int repetitions)
    {
        int[] sizes = { 1, 16, 256, 4096 };
        Console.WriteLine("mode,batch,observed_rows,ascii_bytes,median_ms,p95_ms");
        foreach (int size in sizes)
        {
            var references = new Trace[size];
            var candidates = new Trace[size];
            var csv = new string[size];
            int rows = 0;
            int bytes = 0;
            for (int i = 0; i < size; i++)
            {
                references[i] = BuildCapture(i);
                csv[i] = SerializeObserved(references[i], i);
                candidates[i] = ReadCsv(csv[i]);
                int expected = i % 8 == 1 ? 3 : i % 8 == 2 ? 2 : i % 8 == 3 ? 1 : 0;
                Require(Check(references[i], candidates[i], 2) == expected, "Unexpected serialized fixture result.");
                rows += candidates[i].Crank.Length + candidates[i].Cam.Length;
                bytes += Encoding.ASCII.GetByteCount(csv[i]);
            }
            foreach (bool parse in new[] { false, true })
            {
                int groups = Math.Max(1, 256 / size);
                int expectedChecksum = 6 * (size / 8);
                var samples = new double[repetitions];
                for (int round = -4; round < repetitions; round++)
                {
                    int checksum = 0;
                    long before = Stopwatch.GetTimestamp();
                    for (int g = 0; g < groups; g++)
                    for (int i = 0; i < size; i++)
                        checksum += Check(references[i], parse ? ReadCsv(csv[i]) : candidates[i], 2);
                    long elapsed = Stopwatch.GetTimestamp() - before;
                    if (round >= 0) samples[round] = elapsed * 1e3 / Stopwatch.Frequency / groups;
                    Require(checksum == expectedChecksum * groups, "Unexpected serialized benchmark checksum.");
                }
                Array.Sort(samples);
                Console.WriteLine(FormattableString.Invariant($"{(parse ? "csv+compare" : "predecoded")},{size},{rows},{bytes},{samples[samples.Length / 2]:F6},{samples[(int)Math.Ceiling(samples.Length * 0.95) - 1]:F6}"));
            }
        }
    }
}
'@

[PukCpuOracle]::Run($Repetitions)
[PukCpuOracle]::RunSerialized($Repetitions)
