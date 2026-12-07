param([ValidateRange(3,101)][int]$Repetitions = 21)

$ErrorActionPreference = 'Stop'
$oracle = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'NVIDIA.OpenClSweep.ps1')
$source = [regex]::Match($oracle, "(?s)Add-Type -TypeDefinition @'\r?\n(.*?)\r?\n'@").Groups[1].Value
if (-not $source.EndsWith('}')) { throw 'Could not read the benchmark C# source.' }

$comparison = @'

    public static void RunPeriodicComparison(int repetitions)
    {
        const int lags = 256, templateCount = 3, period = 60 * 16;
        short[] observed, templates;
        BuildData(templateCount, lags, out observed, out templates);
        var reference = new long[lags * templateCount];
        var scores = new long[reference.Length];
        Cpu(templates, observed, lags, reference);

        var highRuns = new int[templateCount][];
        for (int t = 0; t < templateCount; t++) {
            int baseIndex = t * Samples;
            for (int i = 0; i < Samples; i++)
                if (templates[baseIndex + i] != templates[baseIndex + i % period])
                    throw new InvalidOperationException("Template is not periodic.");
            var starts = new System.Collections.Generic.List<int>();
            for (int slot = 0; slot < 60; slot++) {
                int start = slot * 16;
                if (templates[baseIndex + start] == 900) starts.Add(start);
                for (int i = 0; i < 16; i++) {
                    int expected = i < 7 && templates[baseIndex + start] == 900 ? 900 : -700;
                    if (templates[baseIndex + start + i] != expected)
                        throw new InvalidOperationException("Template is not the expected two-level shape.");
                }
            }
            highRuns[t] = starts.ToArray();
        }

        var prefix = new long[observed.Length + 1];
        var stridedWindows = new long[observed.Length + period];
        var times = new double[repetitions];
        for (int run = -5; run < repetitions; run++) {
            long startTime = Stopwatch.GetTimestamp();
            for (int i = 0; i < observed.Length; i++) prefix[i + 1] = prefix[i] + observed[i];
            for (int i = observed.Length - 7; i >= 0; i--)
                stridedWindows[i] = prefix[i + 7] - prefix[i] + stridedWindows[i + period];
            for (int t = 0; t < templateCount; t++)
            for (int lag = 0; lag < lags; lag++) {
                long high = 0;
                long endAdjustment = 0;
                int full = Samples / period * period;
                int tail = Samples - full;
                foreach (int runStart in highRuns[t]) {
                    int begin = lag + runStart;
                    high += stridedWindows[begin] - stridedWindows[begin + full];
                    int width = Math.Min(7, tail - runStart);
                    if (width > 0) endAdjustment += prefix[begin + full + width] - prefix[begin + full];
                }
                scores[t * lags + lag] = -700 * (prefix[lag + Samples] - prefix[lag]) + 1600 * (high + endAdjustment);
            }
            double elapsed = Milliseconds(startTime);
            for (int i = 0; i < scores.Length; i++)
                if (scores[i] != reference[i]) throw new InvalidOperationException("Score parity failed at " + i);
            if (run >= 0) times[run] = elapsed;
        }
        Array.Sort(times);
        Console.WriteLine(FormattableString.Invariant($"periodic CPU full scoring: {scores.Length}/{scores.Length} exact, median {times[repetitions/2]:F6} ms, p95 {times[(int)Math.Ceiling(repetitions*.95)-1]:F6} ms"));
    }
}
'@

Add-Type -TypeDefinition ($source.Substring(0, $source.Length - 1) + $comparison)
[PukOpenClSweep]::RunPeriodicComparison($Repetitions)
