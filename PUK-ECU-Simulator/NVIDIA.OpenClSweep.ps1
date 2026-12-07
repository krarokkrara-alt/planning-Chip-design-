param([ValidateRange(3,101)][int]$Repetitions = 21, [switch]$PhaseOnly, [switch]$RawInput)

$ErrorActionPreference = 'Stop'
if ($PhaseOnly -and $RawInput) { throw 'Select only one benchmark mode.' }
Add-Type -TypeDefinition @'
using System;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Numerics;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Threading.Tasks;

public static class PukOpenClSweep
{
    [DllImport("OpenCL.dll")] private static extern int clGetPlatformIDs(uint n, [Out] IntPtr[] platforms, out uint count);
    [DllImport("OpenCL.dll")] private static extern int clGetDeviceIDs(IntPtr platform, ulong type, uint n, [Out] IntPtr[] devices, out uint count);
    [DllImport("OpenCL.dll")] private static extern int clGetDeviceInfo(IntPtr device, uint property, UIntPtr length, [Out] byte[] value, out UIntPtr required);
    [DllImport("OpenCL.dll")] private static extern IntPtr clCreateContext(IntPtr properties, uint count, IntPtr[] devices, IntPtr callback, IntPtr data, out int status);
    [DllImport("OpenCL.dll")] private static extern IntPtr clCreateCommandQueue(IntPtr context, IntPtr device, ulong properties, out int status);
    [DllImport("OpenCL.dll")] private static extern IntPtr clCreateProgramWithSource(IntPtr context, uint count, [MarshalAs(UnmanagedType.LPArray, ArraySubType=UnmanagedType.LPStr)] string[] source, IntPtr lengths, out int status);
    [DllImport("OpenCL.dll")] private static extern int clBuildProgram(IntPtr program, uint count, IntPtr[] devices, string options, IntPtr callback, IntPtr data);
    [DllImport("OpenCL.dll")] private static extern int clGetProgramBuildInfo(IntPtr program, IntPtr device, uint property, UIntPtr length, [Out] byte[] value, out UIntPtr required);
    [DllImport("OpenCL.dll")] private static extern IntPtr clCreateKernel(IntPtr program, string name, out int status);
    [DllImport("OpenCL.dll")] private static extern IntPtr clCreateBuffer(IntPtr context, ulong flags, UIntPtr size, IntPtr host, out int status);
    [DllImport("OpenCL.dll", EntryPoint="clSetKernelArg")] private static extern int SetBuffer(IntPtr kernel, uint index, UIntPtr size, ref IntPtr value);
    [DllImport("OpenCL.dll", EntryPoint="clSetKernelArg")] private static extern int SetInt(IntPtr kernel, uint index, UIntPtr size, ref int value);
    [DllImport("OpenCL.dll")] private static extern int clEnqueueWriteBuffer(IntPtr queue, IntPtr buffer, uint blocking, UIntPtr offset, UIntPtr size, short[] value, uint waits, IntPtr events, IntPtr result);
    [DllImport("OpenCL.dll")] private static extern int clEnqueueReadBuffer(IntPtr queue, IntPtr buffer, uint blocking, UIntPtr offset, UIntPtr size, [Out] long[] value, uint waits, IntPtr events, IntPtr result);
    [DllImport("OpenCL.dll")] private static extern int clEnqueueNDRangeKernel(IntPtr queue, IntPtr kernel, uint rank, IntPtr offset, UIntPtr[] global, UIntPtr[] local, uint waits, IntPtr events, IntPtr result);
    [DllImport("OpenCL.dll")] private static extern int clFinish(IntPtr queue);
    [DllImport("OpenCL.dll")] private static extern int clReleaseMemObject(IntPtr buffer);
    [DllImport("OpenCL.dll")] private static extern int clReleaseKernel(IntPtr kernel);
    [DllImport("OpenCL.dll")] private static extern int clReleaseProgram(IntPtr program);
    [DllImport("OpenCL.dll")] private static extern int clReleaseCommandQueue(IntPtr queue);
    [DllImport("OpenCL.dll")] private static extern int clReleaseContext(IntPtr context);

    private const string Source = @"
        __kernel void match(__global const short* observed, __global const short* templates,
                            __global long* scores, int samples, int lags) {
            size_t item = get_group_id(0);
            int lane = get_local_id(0);
            int templateOffset = (item / lags) * samples;
            int lag = item % lags;
            long subtotal = 0;
            for (int i = lane; i < samples; i += 256)
                subtotal += (int)templates[templateOffset + i] * (int)observed[lag + i];
            __local long partial[256];
            partial[lane] = subtotal;
            barrier(CLK_LOCAL_MEM_FENCE);
            for (int stride = 128; stride > 0; stride /= 2) {
                if (lane < stride) partial[lane] += partial[lane + stride];
                barrier(CLK_LOCAL_MEM_FENCE);
            }
            if (lane == 0) scores[item] = partial[0];
        }";

    private const int Samples = 30720;
    private const int Shift = 23;

    private static UIntPtr Size(int length) { return (UIntPtr)(uint)length; }
    private static void Check(int result, string operation)
    {
        if (result != 0) throw new InvalidOperationException(operation + ": " + result);
    }
    private static double Milliseconds(long start) { return (Stopwatch.GetTimestamp() - start) * 1000d / Stopwatch.Frequency; }

    private static string DeviceInfo(IntPtr device, uint property)
    {
        UIntPtr length;
        Check(clGetDeviceInfo(device, property, UIntPtr.Zero, null, out length), "clGetDeviceInfo size");
        var value = new byte[length.ToUInt32()];
        Check(clGetDeviceInfo(device, property, length, value, out length), "clGetDeviceInfo value");
        return Encoding.UTF8.GetString(value).TrimEnd('\0');
    }

    private static IntPtr FindNvidia()
    {
        uint count;
        Check(clGetPlatformIDs(0, null, out count), "clGetPlatformIDs size");
        var platforms = new IntPtr[count];
        Check(clGetPlatformIDs(count, platforms, out count), "clGetPlatformIDs values");
        foreach (IntPtr platform in platforms)
        {
            int status = clGetDeviceIDs(platform, 4, 0, null, out count);
            if (status == -1) continue;
            Check(status, "clGetDeviceIDs size");
            var devices = new IntPtr[count];
            Check(clGetDeviceIDs(platform, 4, count, devices, out count), "clGetDeviceIDs values");
            foreach (IntPtr device in devices)
                if (DeviceInfo(device, 0x102C).IndexOf("NVIDIA", StringComparison.OrdinalIgnoreCase) >= 0) return device;
        }
        throw new InvalidOperationException("No NVIDIA OpenCL GPU.");
    }

    private static short Sample(int i, int template, string fixture)
    {
        int slot = (i / 16) % 60;
        bool missing = template == 0 ? slot == 53 || slot == 54 : slot == 58 || slot == 59 || (template == 1 && slot == 41);
        if (fixture == "dense")
        {
            uint value = unchecked((uint)i * 747796405u + (uint)template * 2891336453u);
            value = unchecked(((value >> ((int)(value >> 28) + 4)) ^ value) * 277803737u);
            value = (value >> 22) ^ value;
            return (short)((int)(value % 1801u) - 900);
        }
        if (fixture == "varied")
        {
            int revolution = i / (60 * 16);
            int phase = i % 16;
            int width = 5 + (revolution + slot) % 5;
            return (short)(!missing && phase < width ? 535 + 17 * phase + (revolution * 17 + slot * 13) % 211 : -700 + (revolution % 3) * 39);
        }
        return (short)(!missing && i % 16 < 7 ? 900 : -700);
    }

    private static void BuildData(int templateCount, int lags, out short[] observed, out short[] templates)
    {
        BuildData(templateCount, lags, out observed, out templates, "periodic");
    }

    private static void BuildData(int templateCount, int lags, out short[] observed, out short[] templates, string fixture)
    {
        templates = new short[templateCount * Samples];
        for (int t = 0; t < templateCount; t++)
        for (int i = 0; i < Samples; i++) templates[t * Samples + i] = Sample(i, templateCount == 1 ? 2 : t, fixture);
        observed = new short[Samples + lags - 1];
        uint state = 99173;
        for (int i = 0; i < observed.Length; i++)
        {
            state = unchecked(1664525u * state + 1013904223u);
            int source = i - Shift;
            int signal = source >= 0 && source < Samples ? Sample(source, 2, fixture) : -700;
            observed[i] = (short)(signal + (int)((state >> 24) % 61) - 30);
        }
    }

    private sealed class FftPlan
    {
        private readonly Complex[][] templateSpectra;
        private readonly Complex[] observedSpectrum;
        private readonly Complex[] scoreSpectrum;
        private readonly Complex[] roots;
        private readonly int[] reversed;

        public FftPlan(short[] templates, int observedLength)
        {
            int length = 1;
            while (length < Samples + observedLength - 1) length *= 2;
            roots = new Complex[length / 2];
            reversed = new int[length];
            for (int i = 0; i < roots.Length; i++) roots[i] = Complex.FromPolarCoordinates(1, -2 * Math.PI * i / length);
            for (int i = 1; i < reversed.Length; i++)
                reversed[i] = reversed[i >> 1] / 2 + (i % 2) * (length / 2);
            templateSpectra = new Complex[templates.Length / Samples][];
            observedSpectrum = new Complex[length];
            scoreSpectrum = new Complex[length];
            for (int template = 0; template < templateSpectra.Length; template++)
            {
                var spectrum = new Complex[length];
                for (int i = 0; i < Samples; i++) spectrum[i] = templates[template * Samples + Samples - i - 1];
                Transform(spectrum, false);
                templateSpectra[template] = spectrum;
            }
        }

        private void Transform(Complex[] data, bool inverse)
        {
            for (int i = 0; i < reversed.Length; i++)
            {
                int other = reversed[i];
                if (i >= other) continue;
                Complex temp = data[i];
                data[i] = data[other];
                data[other] = temp;
            }
            for (int span = 2; span <= data.Length; span *= 2)
            {
                int half = span / 2;
                int stride = data.Length / span;
                for (int begin = 0; begin < data.Length; begin += span)
                for (int i = 0; i < half; i++)
                {
                    Complex root = roots[i * stride];
                    if (inverse) root = Complex.Conjugate(root);
                    Complex low = data[begin + i];
                    Complex high = root * data[begin + i + half];
                    data[begin + i] = low + high;
                    data[begin + i + half] = low - high;
                }
            }
        }

        public void Score(short[] observed, int lags, long[] output)
        {
            Array.Clear(observedSpectrum, 0, observedSpectrum.Length);
            for (int i = 0; i < observed.Length; i++) observedSpectrum[i] = observed[i];
            Transform(observedSpectrum, false);
            for (int template = 0; template < templateSpectra.Length; template++)
            {
                var spectrum = templateSpectra[template];
                for (int i = 0; i < scoreSpectrum.Length; i++) scoreSpectrum[i] = spectrum[i] * observedSpectrum[i];
                Transform(scoreSpectrum, true);
                for (int lag = 0; lag < lags; lag++)
                    output[template * lags + lag] = checked((long)Math.Round(scoreSpectrum[Samples - 1 + lag].Real / scoreSpectrum.Length));
            }
        }
    }

    private static void CpuPeriodic(short[] observed, int lags, int[][] runStarts, long[] prefix, long[] windows, long[] output)
    {
        const int period = 960;
        for (int i = 0; i < observed.Length; i++) prefix[i + 1] = prefix[i] + observed[i];
        for (int i = observed.Length - 7; i >= 0; i--)
            windows[i] = prefix[i + 7] - prefix[i] + windows[i + period];
        for (int t = 0; t < runStarts.Length; t++)
        for (int lag = 0; lag < lags; lag++)
        {
            long highs = 0;
            foreach (int run in runStarts[t]) highs += windows[lag + run] - windows[lag + run + Samples];
            output[t * lags + lag] = -700 * (prefix[lag + Samples] - prefix[lag]) + 1600 * highs;
        }
    }

    private struct AffineRun
    {
        public int Start, End, Level, Slope;
    }

    private static AffineRun[][] BuildAffinePlan(short[] templates)
    {
        var plan = new AffineRun[templates.Length / Samples][];
        for (int t = 0; t < plan.Length; t++)
        {
            var runs = new System.Collections.Generic.List<AffineRun>();
            int offset = t * Samples;
            for (int start = 0; start < Samples;)
            {
                int end = start + 1;
                int level = templates[offset + start];
                int slope = 0;
                if (end + 1 < Samples)
                {
                    int difference = templates[offset + end] - level;
                    if (templates[offset + end + 1] - templates[offset + end] == difference) slope = difference;
                }
                while (end < Samples && templates[offset + end] == level + slope * (end - start)) end++;
                runs.Add(new AffineRun { Start = start, End = end, Level = level, Slope = slope });
                start = end;
            }
            plan[t] = runs.ToArray();
        }
        return plan;
    }

    private static void CpuAffine(short[] observed, int lags, AffineRun[][] plan, long[] prefix, long[] weighted, long[] output)
    {
        for (int i = 0; i < observed.Length; i++)
        {
            prefix[i + 1] = prefix[i] + observed[i];
            weighted[i + 1] = weighted[i] + (long)i * observed[i];
        }
        for (int t = 0; t < plan.Length; t++)
        for (int lag = 0; lag < lags; lag++)
        {
            long total = 0;
            foreach (AffineRun run in plan[t])
            {
                int start = lag + run.Start;
                int end = lag + run.End;
                long sum = prefix[end] - prefix[start];
                total += run.Level * sum;
                if (run.Slope != 0) total += run.Slope * (weighted[end] - weighted[start] - start * sum);
            }
            output[t * lags + lag] = total;
        }
    }

    private static void Cpu(short[] templates, short[] observed, int lags, long[] output)
    {
        for (int item = 0; item < output.Length; item++)
        {
            int offset = item / lags * Samples;
            int lag = item % lags;
            long total = 0;
            for (int i = 0; i < Samples; i++) total += templates[offset + i] * observed[lag + i];
            output[item] = total;
        }
    }

    private static class CaptureBytes
    {
        private const int Magic = 0x31435350; // PSC1, little endian
        private const int StepNs = 1000;

        public static byte[] Encode(short[] samples, string source, bool csv)
        {
            ReadOnlySpan<byte> payload = MemoryMarshal.AsBytes(samples.AsSpan());
            byte[] hash = SHA256.HashData(payload);
            if (csv)
            {
                var text = new StringBuilder();
                text.Append("PSC1,").Append(source).Append(',').Append(StepNs).Append(',').Append(samples.Length).Append(',').Append(Convert.ToHexString(hash)).Append('\n');
                foreach (short sample in samples) text.Append(sample.ToString(CultureInfo.InvariantCulture)).Append('\n');
                return Encoding.UTF8.GetBytes(text.ToString());
            }
            using (var stream = new MemoryStream())
            using (var writer = new BinaryWriter(stream, Encoding.UTF8))
            {
                writer.Write(Magic);
                writer.Write(source);
                writer.Write(StepNs);
                writer.Write(samples.Length);
                writer.Write(hash);
                writer.Write(payload);
                writer.Flush();
                return stream.ToArray();
            }
        }

        public static short[] Decode(byte[] bytes, string source, int count, bool csv)
        {
            using (var stream = new MemoryStream(bytes, false))
            {
                var samples = new short[count];
                byte[] hash;
                if (csv)
                {
                    using (var reader = new StreamReader(stream, Encoding.UTF8))
                    {
                        string[] fields = reader.ReadLine().Split(',');
                        if (fields.Length != 5 || fields[0] != "PSC1" || fields[1] != source || fields[2] != "1000" || int.Parse(fields[3], CultureInfo.InvariantCulture) != count)
                            throw new InvalidDataException("CSV capture metadata mismatch.");
                        hash = Convert.FromHexString(fields[4]);
                        for (int i = 0; i < count; i++) samples[i] = short.Parse(reader.ReadLine(), CultureInfo.InvariantCulture);
                        if (reader.ReadLine() != null) throw new InvalidDataException("CSV trailing sample.");
                    }
                }
                else
                {
                    using (var reader = new BinaryReader(stream, Encoding.UTF8))
                    {
                        if (reader.ReadInt32() != Magic || reader.ReadString() != source || reader.ReadInt32() != StepNs || reader.ReadInt32() != count)
                            throw new InvalidDataException("Binary capture metadata mismatch.");
                        hash = reader.ReadBytes(32);
                        if (stream.Length - stream.Position != 2L * count) throw new InvalidDataException("Binary capture length mismatch.");
                        stream.ReadExactly(MemoryMarshal.AsBytes(samples.AsSpan()));
                    }
                }
                if (!CryptographicOperations.FixedTimeEquals(hash, SHA256.HashData(MemoryMarshal.AsBytes(samples.AsSpan()))))
                    throw new InvalidDataException("Capture sample hash mismatch.");
                return samples;
            }
        }
    }

    private static void CpuSimd(short[] templates, short[] observed, int lags, long[] output, bool parallel)
    {
        if (parallel)
            Parallel.For(0, output.Length, item => output[item] = ScoreSimd(templates, observed, lags, item));
        else
            for (int item = 0; item < output.Length; item++) output[item] = ScoreSimd(templates, observed, lags, item);
    }

    private static long ScoreSimd(short[] templates, short[] observed, int lags, int item)
    {
        {
            int offset = item / lags * Samples;
            int lag = item % lags;
            long total = 0;
            int vectorLength = Vector<short>.Count;
            for (int first = 0; first < Samples; first += 256)
            {
                int limit = Math.Min(Samples, first + 256);
                Vector<int> low = Vector<int>.Zero;
                Vector<int> high = Vector<int>.Zero;
                int i = first;
                for (; i + vectorLength <= limit; i += vectorLength)
                {
                    Vector<int> tLow, tHigh, oLow, oHigh;
                    Vector.Widen(new Vector<short>(templates, offset + i), out tLow, out tHigh);
                    Vector.Widen(new Vector<short>(observed, lag + i), out oLow, out oHigh);
                    low += tLow * oLow;
                    high += tHigh * oHigh;
                }
                // The fixture is bounded by |sample| <= 930, so the sum
                // over a 256-sample block is safely within signed int32.
                total += Vector.Sum(low) + Vector.Sum(high);
                for (; i < limit; i++) total += templates[offset + i] * observed[lag + i];
            }
            return total;
        }
    }

    private static void RunCase(IntPtr context, IntPtr queue, IntPtr kernel, int templateCount, int lags, int repetitions, string fixture = "periodic", bool phaseOnly = false, bool rawInput = false)
    {
        short[] observed, templates;
        bool periodic = fixture == "periodic";
        BuildData(templateCount, lags, out observed, out templates, fixture);
        var expected = new long[templateCount * lags];
        var output = new long[expected.Length];
        var simdOutput = new long[expected.Length];
        var periodicOutput = new long[expected.Length];
        var prefix = new long[observed.Length + 1];
        var windows = new long[observed.Length + 960];
        var weighted = new long[prefix.Length];
        var affineOutput = new long[expected.Length];
        var runStarts = new int[templateCount][];
        long periodicSetupStart = Stopwatch.GetTimestamp();
        if (periodic)
        for (int t = 0; t < templateCount; t++)
        {
            var runs = new System.Collections.Generic.List<int>();
            for (int slot = 0; slot < 60; slot++)
                if (templates[t * Samples + slot * 16] == 900) runs.Add(slot * 16);
            runStarts[t] = runs.ToArray();
        }
        double periodicSetupMs = Milliseconds(periodicSetupStart);
        long affineSetupStart = Stopwatch.GetTimestamp();
        var affine = periodic || phaseOnly || rawInput ? null : BuildAffinePlan(templates);
        if (affine != null)
            Console.WriteLine(FormattableString.Invariant($"Affine {fixture} template setup={Milliseconds(affineSetupStart):F4} ms, runs={string.Join(",", Array.ConvertAll(affine, a => a.Length))}"));
        long fftSetupStart = Stopwatch.GetTimestamp();
        var fft = lags >= 256 && !rawInput ? new FftPlan(templates, observed.Length) : null;
        var fftOutput = new long[expected.Length];
        if (fft != null) Console.WriteLine(FormattableString.Invariant($"FFT {fixture} template setup={Milliseconds(fftSetupStart):F4} ms"));
        Cpu(templates, observed, lags, expected);
        var observedBytes = Size(observed.Length * 2);
        var templateBytes = Size(templates.Length * 2);
        var outputBytes = Size(output.Length * 8);
        IntPtr obs = IntPtr.Zero, tmpl = IntPtr.Zero, scores = IntPtr.Zero;
        long allocationStart = Stopwatch.GetTimestamp();
        try
        {
            int status;
            obs = clCreateBuffer(context, 4, observedBytes, IntPtr.Zero, out status); Check(status, "create observed buffer");
            tmpl = clCreateBuffer(context, 4, templateBytes, IntPtr.Zero, out status); Check(status, "create template buffer");
            scores = clCreateBuffer(context, 2, outputBytes, IntPtr.Zero, out status); Check(status, "create score buffer");
            double allocationMs = Milliseconds(allocationStart);
            var pointerSize = Size(IntPtr.Size);
            Check(SetBuffer(kernel, 0, pointerSize, ref obs), "arg observed");
            Check(SetBuffer(kernel, 1, pointerSize, ref tmpl), "arg templates");
            Check(SetBuffer(kernel, 2, pointerSize, ref scores), "arg scores");
            int samplesPerTemplate = Samples;
            Check(SetInt(kernel, 3, Size(4), ref samplesPerTemplate), "arg samples");
            Check(SetInt(kernel, 4, Size(4), ref lags), "arg lags");
            var global = new[] { Size(output.Length * 256) };
            var local = new[] { Size(256) };

            Action<short[]> writeObserved = values => Check(clEnqueueWriteBuffer(queue, obs, 1, UIntPtr.Zero, observedBytes, values, 0, IntPtr.Zero, IntPtr.Zero), "upload observed");
            Action write = () => {
                writeObserved(observed);
                Check(clEnqueueWriteBuffer(queue, tmpl, 1, UIntPtr.Zero, templateBytes, templates, 0, IntPtr.Zero, IntPtr.Zero), "upload templates");
            };
            Action kernelAndSync = () => {
                Check(clEnqueueNDRangeKernel(queue, kernel, 1, IntPtr.Zero, global, local, 0, IntPtr.Zero, IntPtr.Zero), "enqueue kernel");
                Check(clFinish(queue), "synchronize kernel");
            };
            Action read = () => Check(clEnqueueReadBuffer(queue, scores, 1, UIntPtr.Zero, outputBytes, output, 0, IntPtr.Zero, IntPtr.Zero), "download scores");
            Action verify = () => {
                for (int i = 0; i < output.Length; i++)
                    if (output[i] != expected[i]) throw new InvalidOperationException("CPU/OpenCL score mismatch at candidate " + i);
            };
            long start = Stopwatch.GetTimestamp();
            write(); kernelAndSync(); read();
            double firstUse = Milliseconds(start);
            verify();
            Console.WriteLine(FormattableString.Invariant($"case {templateCount}x{lags} {fixture}: alloc={allocationMs:F4} ms first transfer+kernel+return={firstUse:F4} ms parity={output.Length}/{output.Length} prefix template setup={periodicSetupMs:F4} ms"));

            if (rawInput)
            {
                Action<short[]> scoreCpu = values => {
                    if (periodic && lags >= 32) CpuPeriodic(values, lags, runStarts, prefix, windows, simdOutput);
                    else CpuSimd(templates, values, lags, simdOutput, lags >= 32);
                };
                Action<short[]> scoreGpu = values => { writeObserved(values); kernelAndSync(); read(); };
                MeasureRaw(observed, expected, simdOutput, output, scoreCpu, scoreGpu, fixture + "/" + templateCount + "x" + lags, repetitions);
                return;
            }

            if (phaseOnly) MeasurePhaseLookup(expected, repetitions);

            var stages = new double[11][];
            for (int i = 0; i < stages.Length; i++) stages[i] = new double[repetitions];
            for (int i = -4; i < repetitions; i++)
            {
                double[] times = new double[stages.Length];
                if (!phaseOnly)
                {
                    start = Stopwatch.GetTimestamp(); Cpu(templates, observed, lags, expected); times[0] = Milliseconds(start);
                }
                long fullStart = Stopwatch.GetTimestamp();
                start = Stopwatch.GetTimestamp(); write(); times[1] = Milliseconds(start);
                start = Stopwatch.GetTimestamp(); kernelAndSync(); times[2] = Milliseconds(start);
                start = Stopwatch.GetTimestamp(); read(); times[3] = Milliseconds(start);
                times[4] = Milliseconds(fullStart);
                verify();
                start = Stopwatch.GetTimestamp(); kernelAndSync(); read(); times[5] = Milliseconds(start);
                verify();
                if (!phaseOnly)
                {
                    start = Stopwatch.GetTimestamp(); CpuSimd(templates, observed, lags, simdOutput, false); times[6] = Milliseconds(start);
                    for (int c = 0; c < expected.Length; c++)
                        if (simdOutput[c] != expected[c]) throw new InvalidOperationException("CPU SIMD score mismatch at candidate " + c);
                }
                start = Stopwatch.GetTimestamp(); CpuSimd(templates, observed, lags, simdOutput, true); times[7] = Milliseconds(start);
                for (int c = 0; c < expected.Length; c++)
                    if (simdOutput[c] != expected[c]) throw new InvalidOperationException("CPU parallel SIMD score mismatch at candidate " + c);
                if (periodic)
                {
                    start = Stopwatch.GetTimestamp(); CpuPeriodic(observed, lags, runStarts, prefix, windows, periodicOutput); times[8] = Milliseconds(start);
                    for (int c = 0; c < expected.Length; c++)
                        if (periodicOutput[c] != expected[c]) throw new InvalidOperationException("CPU periodic score mismatch at candidate " + c);
                }
                if (fft != null)
                {
                    start = Stopwatch.GetTimestamp(); fft.Score(observed, lags, fftOutput); times[9] = Milliseconds(start);
                    for (int c = 0; c < expected.Length; c++)
                        if (fftOutput[c] != expected[c]) throw new InvalidOperationException("CPU rounded FFT score mismatch at candidate " + c);
                }
                if (affine != null)
                {
                    start = Stopwatch.GetTimestamp(); CpuAffine(observed, lags, affine, prefix, weighted, affineOutput); times[10] = Milliseconds(start);
                    for (int c = 0; c < expected.Length; c++)
                        if (affineOutput[c] != expected[c]) throw new InvalidOperationException("CPU affine prefix score mismatch at candidate " + c);
                }
                if (i >= 0)
                    for (int s = 0; s < stages.Length; s++) stages[s][i] = times[s];
            }
            string[] stageNames = { "CPU scalar", "H2D", "enqueue+sync", "D2H", "full", "retained-input+return", "CPU SIMD", "CPU parallel SIMD", "CPU periodic prefix", "CPU cached-template FFT rounded", "CPU affine prefix" };
            for (int s = 0; s < stages.Length; s++)
            {
                if ((s == 8 && !periodic) || (s == 9 && fft == null) || (s == 10 && affine == null)) continue;
                if (phaseOnly && (s == 0 || s == 6)) continue;
                Array.Sort(stages[s]);
                Console.WriteLine(FormattableString.Invariant($"{stageNames[s]},{stages[s][repetitions/2]:F6},{stages[s][(int)Math.Ceiling(repetitions*.95)-1]:F6}"));
            }
        }
        finally
        {
            if (scores != IntPtr.Zero) clReleaseMemObject(scores);
            if (tmpl != IntPtr.Zero) clReleaseMemObject(tmpl);
            if (obs != IntPtr.Zero) clReleaseMemObject(obs);
        }
    }

    private static void MeasureRaw(short[] observed, long[] expected, long[] cpuOutput, long[] gpuOutput,
        Action<short[]> scoreCpu, Action<short[]> scoreGpu, string fixture, int repetitions)
    {
        foreach (bool csv in new[] { false, true })
        {
            string provenance = "PUK-synthetic/" + fixture;
            long before = Stopwatch.GetTimestamp();
            byte[] payload = CaptureBytes.Encode(observed, provenance, csv);
            double encode = Milliseconds(before);
            string format = csv ? "CSV" : "binary";
            Console.WriteLine(FormattableString.Invariant($"raw {fixture} {format} bytes={payload.Length} one encode={encode:F4} ms"));
            if (!csv)
            {
                var modified = (byte[])payload.Clone();
                modified[modified.Length - 1] ^= 1;
                bool rejected = false;
                try { CaptureBytes.Decode(modified, provenance, observed.Length, false); }
                catch (InvalidDataException) { rejected = true; }
                if (!rejected) throw new InvalidOperationException("Altered binary capture passed hash check.");
            }
            string[] stageNames = { "decode", "bytes->CPU scores", "bytes->GPU scores" };
            var times = new[] { new double[repetitions], new double[repetitions], new double[repetitions] };
            for (int repeat = -4; repeat < repetitions; repeat++)
            for (int stage = 0; stage < stageNames.Length; stage++)
            {
                before = Stopwatch.GetTimestamp();
                short[] decoded = CaptureBytes.Decode(payload, provenance, observed.Length, csv);
                if (stage == 1) scoreCpu(decoded);
                if (stage == 2) scoreGpu(decoded);
                double elapsed = Milliseconds(before);
                if (repeat >= 0) times[stage][repeat] = elapsed;
                if (stage > 0)
                {
                    long[] scores = stage == 1 ? cpuOutput : gpuOutput;
                    for (int i = 0; i < expected.Length; i++)
                        if (scores[i] != expected[i]) throw new InvalidOperationException("Raw parity mismatch at " + i);
                }
            }
            for (int stage = 0; stage < stageNames.Length; stage++)
            {
                Array.Sort(times[stage]);
                Console.WriteLine(FormattableString.Invariant($"{stageNames[stage]},{times[stage][repetitions/2]:F6},{times[stage][(int)Math.Ceiling(repetitions*.95)-1]:F6}"));
            }
        }
    }

    private static void MeasurePhaseLookup(long[] sequence, int repetitions)
    {
        const int queryCount = 512;
        const int window = 16;
        const int batches = 16;
        var offsets = new int[queryCount];
        for (int i = 0; i < offsets.Length; i++) offsets[i] = i * 179 % (sequence.Length - window + 1);
        var times = new double[repetitions];
        long previous = 0;
        for (int round = -4; round < repetitions; round++)
        {
            long checksum = 0;
            long before = Stopwatch.GetTimestamp();
            for (int batch = 0; batch < batches; batch++)
            foreach (int start in offsets)
            {
                long best = long.MinValue;
                for (int index = start; index < start + window; index++)
                    if (sequence[index] > best) best = sequence[index];
                checksum += best;
            }
            double elapsed = Milliseconds(before) / batches;
            if (round != -4 && checksum != previous) throw new InvalidOperationException("Inconsistent phase index results.");
            previous = checksum;
            if (round >= 0) times[round] = elapsed;
        }
        Array.Sort(times);
        Console.WriteLine(FormattableString.Invariant($"cached phase index ({queryCount} windows x {window} scores),{times[repetitions/2]:F6},{times[(int)Math.Ceiling(repetitions*.95)-1]:F6}"));
    }

    public static void Run(int repetitions, bool phaseOnly, bool rawInput)
    {
        long start = Stopwatch.GetTimestamp();
        IntPtr device = FindNvidia();
        Console.WriteLine(DeviceInfo(device, 0x102B) + " | " + DeviceInfo(device, 0x102C) + " | " + DeviceInfo(device, 0x102F) + " | driver " + DeviceInfo(device, 0x102D));
        Console.WriteLine($"CPU SIMD hardware acceleration={Vector.IsHardwareAccelerated}, short lanes={Vector<short>.Count}");
        IntPtr context = IntPtr.Zero, queue = IntPtr.Zero, program = IntPtr.Zero, kernel = IntPtr.Zero;
        try
        {
            int status;
            context = clCreateContext(IntPtr.Zero, 1, new[] { device }, IntPtr.Zero, IntPtr.Zero, out status); Check(status, "create context");
            queue = clCreateCommandQueue(context, device, 0, out status); Check(status, "create queue");
            double setup = Milliseconds(start);
            start = Stopwatch.GetTimestamp();
            program = clCreateProgramWithSource(context, 1, new[] { Source }, IntPtr.Zero, out status); Check(status, "create program");
            status = clBuildProgram(program, 1, new[] { device }, "-cl-std=CL1.2", IntPtr.Zero, IntPtr.Zero);
            if (status != 0)
            {
                UIntPtr length;
                Check(clGetProgramBuildInfo(program, device, 0x1183, UIntPtr.Zero, null, out length), "build log length");
                var log = new byte[length.ToUInt32()];
                Check(clGetProgramBuildInfo(program, device, 0x1183, length, log, out length), "build log");
                throw new InvalidOperationException("OpenCL build failed: " + Encoding.UTF8.GetString(log));
            }
            kernel = clCreateKernel(program, "match", out status); Check(status, "create kernel");
            Console.WriteLine(FormattableString.Invariant($"device/context/queue={setup:F3} ms program/build/kernel={Milliseconds(start):F3} ms"));
            Console.WriteLine("stage,median_ms,p95_ms");
            if (rawInput)
            {
                if (!BitConverter.IsLittleEndian) throw new NotSupportedException("PSC1 requires a little-endian host.");
                RunCase(context, queue, kernel, 1, 1, repetitions, "periodic", rawInput: true);
                RunCase(context, queue, kernel, 1, 32, repetitions, "varied", rawInput: true);
                RunCase(context, queue, kernel, 3, 256, repetitions, "periodic", rawInput: true);
                RunCase(context, queue, kernel, 3, 256, repetitions, "varied", rawInput: true);
            }
            else if (phaseOnly)
            {
                foreach (int lags in new[] { 256, 1024, 4096 }) RunCase(context, queue, kernel, 1, lags, repetitions, "varied", true);
            }
            else
            {
                foreach (int lags in new[] { 1, 32, 256 })
                foreach (int templates in new[] { 1, 3 }) RunCase(context, queue, kernel, templates, lags, repetitions);
                RunCase(context, queue, kernel, 3, 256, repetitions, "varied");
                RunCase(context, queue, kernel, 3, 256, repetitions, "dense");
            }
        }
        finally
        {
            if (kernel != IntPtr.Zero) clReleaseKernel(kernel);
            if (program != IntPtr.Zero) clReleaseProgram(program);
            if (queue != IntPtr.Zero) clReleaseCommandQueue(queue);
            if (context != IntPtr.Zero) clReleaseContext(context);
        }
    }
}
'@

[PukOpenClSweep]::Run($Repetitions, $PhaseOnly.IsPresent, $RawInput.IsPresent)
