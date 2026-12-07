param([ValidateRange(3,101)][int]$Repetitions = 31)

$ErrorActionPreference = 'Stop'
$oracle = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'NVIDIA.OpenClSweep.ps1')
$source = [regex]::Match($oracle, "(?s)Add-Type -TypeDefinition @'\r?\n(.*?)\r?\n'@").Groups[1].Value
if (-not $source.EndsWith('}')) { throw 'Could not read the benchmark C# source.' }

$comparison = @'

    private struct TemplateRun
    {
        public int Start, End, Level, Slope;
    }

    private static TemplateRun[][] PlanRuns(short[] templates, int templateCount, bool affine)
    {
        var plan = new TemplateRun[templateCount][];
        for (int t = 0; t < templateCount; t++)
        {
            var runs = new System.Collections.Generic.List<TemplateRun>();
            int offset = t * Samples;
            for (int start = 0; start < Samples;)
            {
                int end = start + 1;
                int level = templates[offset + start];
                int slope = 0;
                if (affine && end + 1 < Samples)
                {
                    int difference = templates[offset + end] - level;
                    if (templates[offset + end + 1] - templates[offset + end] == difference) slope = difference;
                }
                while (end < Samples && templates[offset + end] == level + slope * (end - start)) end++;
                runs.Add(new TemplateRun { Start = start, End = end, Level = level, Slope = slope });
                start = end;
            }
            plan[t] = runs.ToArray();
        }
        return plan;
    }

    private static void ScoreRuns(short[] observed, int lags, TemplateRun[][] plan, bool affine,
        long[] prefix, long[] weighted, long[] scores)
    {
        for (int i = 0; i < observed.Length; i++) prefix[i + 1] = prefix[i] + observed[i];
        if (affine)
            for (int i = 0; i < observed.Length; i++) weighted[i + 1] = weighted[i] + (long)i * observed[i];

        for (int t = 0; t < plan.Length; t++)
        for (int lag = 0; lag < lags; lag++)
        {
            long total = 0;
            foreach (TemplateRun run in plan[t])
            {
                int start = lag + run.Start;
                int end = lag + run.End;
                long sum = prefix[end] - prefix[start];
                total += run.Level * sum;
                if (run.Slope != 0) total += run.Slope * (weighted[end] - weighted[start] - start * sum);
            }
            scores[t * lags + lag] = total;
        }
    }

    public static void RunGeneralizedComparison(int repetitions)
    {
        const int lags = 256, templateCount = 3;
        BuildData(templateCount, lags, out short[] observed, out short[] templates, true);
        var reference = new long[lags * templateCount];
        var scores = new long[reference.Length];
        var prefix = new long[observed.Length + 1];
        var weighted = new long[prefix.Length];
        Cpu(templates, observed, lags, reference);
        Console.WriteLine(FormattableString.Invariant($"fixture samples={Samples} observed={observed.Length} scores={scores.Length}"));

        foreach (bool affine in new[] { false, true })
        {
            TemplateRun[][] plan = PlanRuns(templates, templateCount, affine);
            Console.WriteLine($"{(affine ? "affine" : "constant")} runs={string.Join(",", Array.ConvertAll(plan, runs => runs.Length))}");
            foreach (bool rebuild in new[] { false, true })
            {
                var times = new double[repetitions];
                for (int run = -5; run < repetitions; run++)
                {
                    long start = Stopwatch.GetTimestamp();
                    if (rebuild) plan = PlanRuns(templates, templateCount, affine);
                    ScoreRuns(observed, lags, plan, affine, prefix, weighted, scores);
                    double elapsed = Milliseconds(start);
                    for (int i = 0; i < scores.Length; i++)
                        if (scores[i] != reference[i]) throw new InvalidOperationException("Score parity failed at " + i);
                    if (run >= 0) times[run] = elapsed;
                }
                Array.Sort(times);
                Console.WriteLine(FormattableString.Invariant($"{(affine ? "affine" : "constant")} {(rebuild ? "plan+prefix+score" : "prefix+score")}: {scores.Length}/{scores.Length} exact, median {times[repetitions/2]:F6} ms, p95 {times[(int)Math.Ceiling(repetitions*.95)-1]:F6} ms"));
            }
        }
    }
}
'@

Add-Type -TypeDefinition ($source.Substring(0, $source.Length - 1) + $comparison)
[PukOpenClSweep]::RunGeneralizedComparison($Repetitions)
