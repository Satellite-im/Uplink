# What the report takes from dart_code_linter's 180 MB of metrics: where each function begins and ends, and how many ways
# there are through it (cyclomatic complexity). tool/ci/messaging-quality.yml, read by tool/ci/quality_report.dart.
[
  .records[]
  | {
      path,
      functions: (.functions | map_values({
        line: .codeSpan.start.line,
        end: .codeSpan.end.line,
        ways: ([.metrics[] | select(.metricsId == "cyclomatic-complexity") | .value] | first // 1)
      }))
    }
  | select(.functions != {})
]
