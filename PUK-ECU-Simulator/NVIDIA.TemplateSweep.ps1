param([ValidateRange(3,101)][int]$Repetitions = 15)

$ErrorActionPreference = 'Stop'

Add-Type -TypeDefinition @'
using System;
using System.Diagnostics;

public static class PukTemplateSweep
{
    private static short[] BuildWaveform(int slots, int[] missing, int cycles)
    {
        const int samplesPerSlot = 16;
        var waveform = new short[slots * samplesPerSlot * cycles];
        for (int i = 0; i < waveform.Length; i++)
        {
            int slot = (i / samplesPerSlot) % slots;
            bool omitted = Array.IndexOf(missing, slot) >= 0;
            waveform[i] = (short)(!omitted && i % samplesPerSlot < 7 ? 900 : -700);
        }
        return waveform;
    }

    private static short[] Observe(short[] waveform, int shift, int maximumShift)
    {
        var observed = new short[waveform.Length + maximumShift];
        uint state = 99173;
        for (int i = 0; i < observed.Length; i++)
        {
            state = unchecked(1664525u * state + 1013904223u);
            int source = i - shift;
            int signal = source >= 0 && source < waveform.Length ? waveform[source] : -700;
            observed[i] = (short)(signal + (int)((state >> 24) % 61) - 30);
        }
        return observed;
    }

    private static long Correlate(short[] template, short[] observed, int lag)
    {
        long total = 0;
        for (int i = 0; i < template.Length; i++)
            total += template[i] * observed[lag + i];
        return total;
    }

    private static long Sweep(short[][] templates, short[] observed, long[] scores, int lags)
    {
        long maximum = long.MinValue;
        for (int k = 0; k < templates.Length; k++)
        for (int lag = 0; lag < lags; lag++)
        {
            long score = Correlate(templates[k], observed, lag);
            scores[k * lags + lag] = score;
            if (score > maximum) maximum = score;
        }
        return maximum;
    }

    public static void Run(int repetitions)
    {
        const int plantedShift = 23;
        const int longestSweep = 256;
        short[] correct = BuildWaveform(60, new[] { 58, 59 }, 32);
        short[] wrong = BuildWaveform(60, new[] { 53, 54 }, 32);
        short[] extraDropout = BuildWaveform(60, new[] { 41, 58, 59 }, 32);
        short[] observed = Observe(correct, plantedShift, longestSweep - 1);
        var verdict = new long[3 * longestSweep];
        long verified = Sweep(new[] { wrong, extraDropout, correct }, observed, verdict, longestSweep);
        if (Array.IndexOf(verdict, verified) != 2 * longestSweep + plantedShift)
            throw new Exception("Failed to recover the planted phase and fault template.");
        Console.WriteLine("Recovered planted lag 23 and intact 60-2 template against alternative and extra-dropout masks.");
        Console.WriteLine("templates,lags,multiplications,unique_input_bytes,logical_input_bytes,result_bytes,median_ms,p95_ms");
        foreach (int lags in new[] { 1, 32, 256 })
        foreach (int templateCount in new[] { 1, 3 })
        {
            short[][] templates = templateCount == 1 ? new[] { correct } : new[] { wrong, extraDropout, correct };
            int candidates = lags * templateCount;
            var scores = new long[candidates];
            int groupedRuns = Math.Max(1, 32 / candidates);
            var samples = new double[repetitions];
            for (int round = -5; round < repetitions; round++)
            {
                long maximum = 0;
                long before = Stopwatch.GetTimestamp();
                for (int g = 0; g < groupedRuns; g++) maximum = Sweep(templates, observed, scores, lags);
                long elapsed = Stopwatch.GetTimestamp() - before;
                if (maximum == long.MinValue) throw new Exception("Unexpected empty result.");
                if (round >= 0) samples[round] = elapsed * 1e3 / Stopwatch.Frequency / groupedRuns;
            }
            Array.Sort(samples);
            long multiplyAccumulates = (long)candidates * correct.Length;
            long uniqueInput = 2L * (templateCount * correct.Length + correct.Length + lags - 1);
            long logicalInput = 4L * multiplyAccumulates;
            Console.WriteLine(FormattableString.Invariant($"{templateCount},{lags},{multiplyAccumulates},{uniqueInput},{logicalInput},{8 * candidates},{samples[repetitions/2]:F6},{samples[(int)Math.Ceiling(repetitions * 0.95)-1]:F6}"));
        }
    }
}
'@

[PukTemplateSweep]::Run($Repetitions)
