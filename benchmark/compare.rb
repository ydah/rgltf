# frozen_string_literal: true

require 'json'

base_path, candidate_path = ARGV
abort 'usage: ruby benchmark/compare.rb BASE.json CANDIDATE.json' unless candidate_path
threshold = Float(ENV.fetch('BENCHMARK_THRESHOLD', '0.30'))
base = JSON.parse(File.read(base_path)).fetch('models')
candidate = JSON.parse(File.read(candidate_path)).fetch('models')
regressions = []

candidate.each do |model, metrics|
  metrics.each do |metric, values|
    baseline = base.fetch(model).fetch(metric).fetch('median')
    current = values.fetch('median')
    change = baseline.zero? ? 0.0 : (current - baseline) / baseline
    puts format('%-24s %-16s base=%0.6fs candidate=%0.6fs change=%+0.1f%%',
                model, metric, baseline, current, change * 100)
    regressions << [model, metric, change] if change > threshold
  end
end

unless regressions.empty?
  regressions.each do |model, metric, change|
    warn format('regression: %s %s increased by %0.1f%%', model, metric, change * 100)
  end
  abort "performance regression exceeded #{(threshold * 100).round}%"
end
