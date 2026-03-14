require "yaml"
require_relative "../lib/guard"

cases = YAML.load_file(File.expand_path("cases.yml", __dir__))
failures = []

cases.each do |test_case|
  input = {
    "tool_name" => test_case["tool_name"],
    "tool_input" => test_case["tool_input"]
  }
  decision = Guard.check(input)

  if decision[:action] == test_case["expect"]
    puts "PASS  #{test_case['name']}"
  else
    puts "FAIL  #{test_case['name']} (expected #{test_case['expect']}, got #{decision[:action]}, rule: #{decision[:rule_id]})"
    failures << test_case
  end
end

puts
puts "#{cases.size - failures.size}/#{cases.size} passed"
exit(failures.empty? ? 0 : 1)
