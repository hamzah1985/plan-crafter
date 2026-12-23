#!/usr/bin/env ruby
# frozen_string_literal: true

# The Plan Crafter release metadata tool.
#
# VERSION is plain semver and identifies a Warehouse release. BUILD is an
# integer that identifies one exact build and is incremented on every build.
# README mirrors are updated with the constants so the UI, source and docs do
# not drift apart.
#
# Usage:
#   ruby scripts/version.rb show cad_drawer
#   ruby scripts/version.rb check cad_drawer
#   ruby scripts/version.rb bump-build cad_drawer
#   ruby scripts/version.rb bump cad_drawer patch
#   ruby scripts/version.rb gate cad_drawer
#   ruby scripts/version.rb publish cad_drawer

require "date"
require "json"

# The registrar sources this tool rewrites carry non-ASCII comments (the
# copyright line). Under a bare environment the default external encoding is
# US-ASCII, which makes the constant matching below raise long before any
# release check runs, so pin the encoding this tool works in.
Encoding.default_external = Encoding::UTF_8

ROOT = File.expand_path("..", __dir__)
MANIFEST_PATH = File.join(__dir__, "versions.json")
LEDGER_DIR = File.join(__dir__, "released")
SEMVER = /\A\d+\.\d+\.\d+\z/.freeze
LITERAL = /'[^']*'|"[^"]*"|\d+/.freeze

def plugin_specs
  @plugin_specs ||= JSON.parse(File.read(MANIFEST_PATH)).fetch("plugins")
end

def plugin_spec(key)
  plugin_specs[key] || abort(
    "version.rb: unknown plugin #{key.inspect}; known: #{plugin_specs.keys.sort.join(', ')}"
  )
end

def absolute_path(spec, relative_path)
  File.join(ROOT, spec.fetch("dir"), relative_path)
end

def constant_index(lines, constant)
  lines.index { |line| line =~ /^\s*#{Regexp.escape(constant)}\s*=/ }
end

def read_constant(path, constant)
  abort("version.rb: missing #{path}") unless File.file?(path)

  lines = File.readlines(path)
  index = constant_index(lines, constant)
  abort("version.rb: #{constant} not found in #{path}") if index.nil?

  right_hand_side = lines[index].split("=", 2)[1].to_s
  match = right_hand_side.match(LITERAL)
  abort("version.rb: could not read #{constant} from #{path}") if match.nil?

  value = match[0]
  if value.start_with?("\"", "'")
    value[1...-1]
  else
    value
  end
end

def write_constant(path, constant, value)
  lines = File.readlines(path)
  index = constant_index(lines, constant)
  abort("version.rb: #{constant} not found in #{path}") if index.nil?

  lines[index] = lines[index].sub(/(=\s*)(#{LITERAL})/) do
    prefix = Regexp.last_match(1)
    old_value = Regexp.last_match(2)
    quote = old_value.start_with?("'") ? "'" : (old_value.start_with?("\"") ? "\"" : "")
    "#{prefix}#{quote}#{value}#{quote}"
  end
  File.open(path, "wb") { |file| file.write(lines.join) }
end

def read_state(key)
  spec = plugin_spec(key)
  versions = spec.fetch("version").map do |target|
    [target, read_constant(absolute_path(spec, target.fetch("file")), target.fetch("const"))]
  end
  builds = spec.fetch("build").map do |target|
    [target, read_constant(absolute_path(spec, target.fetch("file")), target.fetch("const"))]
  end
  {
    :spec => spec,
    :versions => versions,
    :builds => builds,
    :version => versions.first.last,
    :build => builds.first.last
  }
end

def apply_mirrors(state, version, build)
  state[:spec].fetch("mirrors", []).each do |mirror|
    path = absolute_path(state[:spec], mirror.fetch("file"))
    next unless File.file?(path)

    content = File.read(path)
    regex = Regexp.new(mirror.fetch("regex"))
    replacement = mirror.fetch("template")
      .gsub("{version}", version)
      .gsub("{build}", build.to_s)
    updated = content.gsub(regex, replacement)
    File.open(path, "wb") { |file| file.write(updated) } unless updated == content
  end
end

def set_build(key, build)
  state = read_state(key)
  state[:builds].each do |target, _old_value|
    write_constant(
      absolute_path(state[:spec], target.fetch("file")),
      target.fetch("const"),
      build
    )
  end
  apply_mirrors(state, state[:version], build)
end

def set_version(key, version)
  abort("version.rb: #{version.inspect} is not plain semver X.Y.Z") unless version =~ SEMVER

  state = read_state(key)
  state[:versions].each do |target, _old_value|
    write_constant(
      absolute_path(state[:spec], target.fetch("file")),
      target.fetch("const"),
      version
    )
  end
  apply_mirrors(state, version, state[:build])
end

def ledger_path(key)
  File.join(LEDGER_DIR, "#{key}.txt")
end

def ledger_entries(key)
  path = ledger_path(key)
  return [] unless File.file?(path)

  entries = []
  File.readlines(path).each do |line|
    next if line.strip.empty? || line.start_with?("#")

    version, build, date = line.split("\t").map { |value| value.to_s.strip }
    entries << { :version => version, :build => build, :date => date }
  end
  entries
end

def published?(key, version)
  ledger_entries(key).any? { |entry| entry[:version] == version }
end

def check(key)
  state = read_state(key)
  problems = []
  versions = state[:versions].map(&:last)
  builds = state[:builds].map(&:last)

  problems << "VERSION #{state[:version].inspect} is not plain semver X.Y.Z" unless state[:version] =~ SEMVER
  problems << "BUILD #{state[:build].inspect} is not a positive integer" unless state[:build] =~ /\A[1-9]\d*\z/
  problems << "VERSION disagrees between mirrored constants: #{versions.uniq.join(' vs ')}" if versions.uniq.length > 1
  problems << "BUILD disagrees between mirrored constants: #{builds.uniq.join(' vs ')}" if builds.uniq.length > 1

  spec = state[:spec]
  registrar_path = absolute_path(spec, spec.fetch("registrar"))
  assignment = File.readlines(registrar_path).find { |line| line =~ /^\s*\w+\.version\s*=/ }
  if assignment.nil?
    problems << "#{spec.fetch('registrar')}: extension.version assignment is missing"
  else
    right_hand_side = assignment.split("=", 2)[1].to_s.strip
    version_constant = spec.fetch("version").first.fetch("const")
    if right_hand_side != version_constant
      problems << "#{spec.fetch('registrar')}: extension.version must be #{version_constant}, not #{right_hand_side}"
    end
  end

  spec.fetch("mirrors", []).each do |mirror|
    path = absolute_path(spec, mirror.fetch("file"))
    if !File.file?(path)
      problems << "mirror target missing: #{mirror.fetch('file')}"
      next
    end
    matches = File.read(path).scan(Regexp.new(mirror.fetch("regex"))).length
    problems << "mirror #{mirror.fetch('file')} matched #{matches} times; expected once" unless matches == 1
  end
  problems
end

def require_clean!(key)
  problems = check(key)
  return if problems.empty?

  problems.each { |problem| warn "  #{problem}" }
  abort("version.rb: #{key} failed metadata validation")
end

def command_show(key)
  state = read_state(key)
  puts "#{state[:spec].fetch('name')} #{state[:version]} (build #{state[:build]})"
  state[:versions].each do |target, value|
    puts "  version #{target.fetch('const')} = #{value} <- #{target.fetch('file')}"
  end
  state[:builds].each do |target, value|
    puts "  build #{target.fetch('const')} = #{value} <- #{target.fetch('file')}"
  end
end

def command_get(key, field)
  state = read_state(key)
  case field
  when "version" then puts state[:version]
  when "build" then puts state[:build]
  when "tag" then puts "v#{state[:version]}+#{state[:build]}"
  else abort("version.rb: get expects version, build or tag")
  end
end

def command_check(key)
  problems = check(key)
  if problems.empty?
    puts "version.rb: #{key} is clean"
    return
  end

  problems.each { |problem| puts "  #{problem}" }
  exit 1
end

def command_bump_build(key)
  state = read_state(key)
  require_clean!(key)
  next_build = state[:build].to_i + 1
  set_build(key, next_build)
  puts "#{state[:spec].fetch('name')}: build #{state[:build]} -> #{next_build}"
end

def command_bump_version(key, part)
  state = read_state(key)
  require_clean!(key)
  major, minor, patch = state[:version].split(".").map(&:to_i)
  case part
  when "major" then major, minor, patch = major + 1, 0, 0
  when "minor" then minor, patch = minor + 1, 0
  when "patch" then patch += 1
  else abort("version.rb: bump expects major, minor or patch")
  end
  next_version = [major, minor, patch].join(".")
  abort("version.rb: #{next_version} is already published") if published?(key, next_version)
  set_version(key, next_version)
  set_build(key, state[:build].to_i + 1)
  puts "#{state[:spec].fetch('name')}: #{state[:version]} -> #{next_version} (build #{state[:build].to_i + 1})"
end

def command_gate(key)
  require_clean!(key)
  state = read_state(key)
  if published?(key, state[:version])
    abort("version.rb: #{state[:version]} is already published for #{key}; bump the version first")
  end
  puts "version.rb: #{state[:version]} (build #{state[:build]}) is clear to publish"
end

def command_publish(key)
  command_gate(key)
  state = read_state(key)
  Dir.mkdir(LEDGER_DIR) unless Dir.exist?(LEDGER_DIR)
  path = ledger_path(key)
  unless File.file?(path)
    File.open(path, "wb") do |file|
      file.write("# One line per successful Extension Warehouse upload.\n")
      file.write("# version<TAB>build<TAB>date\n")
    end
  end
  File.open(path, "ab") do |file|
    file.write([state[:version], state[:build], Date.today.iso8601].join("\t"))
    file.write("\n")
  end
  puts "version.rb: recorded #{state[:version]} build #{state[:build]} in #{path}"
end

command = ARGV.shift
key = ARGV.shift

case command
when "show" then command_show(key || abort("usage: version.rb show <plugin>"))
when "get" then command_get(key || abort("usage: version.rb get <plugin> <field>"), ARGV.shift || "version")
when "check" then command_check(key || "cad_drawer")
when "bump-build" then command_bump_build(key || abort("usage: version.rb bump-build <plugin>"))
when "bump" then command_bump_version(key || abort("usage: version.rb bump <plugin> patch|minor|major"), ARGV.shift || "patch")
when "gate" then command_gate(key || abort("usage: version.rb gate <plugin>"))
when "publish" then command_publish(key || abort("usage: version.rb publish <plugin>"))
else
  warn "usage: version.rb show|get|check|bump-build|bump|gate|publish cad_drawer"
  exit 2
end
