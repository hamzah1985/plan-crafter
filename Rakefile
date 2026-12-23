# frozen_string_literal: true

# Plan Crafter development and release entry point.
#
# Every command can be run without the rake gem:
#   ruby Rakefile test
#   ruby Rakefile package
#
# When rake is installed, the equivalent `rake test` / `rake package` tasks are
# also available. Keep this file parseable on Ruby 2.2 so the compatibility
# task can run under the same Ruby version embedded in SketchUp 2017.

require "digest"
require "fileutils"
require "rbconfig"
require "tmpdir"

# The shipped sources are UTF-8 and several carry non-ASCII names and comments.
# Under a bare environment (LANG unset gives US-ASCII) File.read and Regexp
# matching raise "invalid byte sequence" long before any real check runs, so the
# tool pins its own text encoding instead of inheriting the shell's.
Encoding.default_external = Encoding::UTF_8
require "zlib"

module CadDrawerTooling
  ROOT = File.expand_path(File.dirname(__FILE__))
  REGISTRAR = File.join(ROOT, "cad_drawer.rb")
  DIST_DIR = File.join(ROOT, "dist")

  # ../scripts/version.rb owns VERSION and BUILD for every plugin in the
  # workspace. `metadata` below still reads the constants directly, as the
  # second pair of eyes on what the tool wrote.
  SHARED_VERSION_TOOL = File.join(File.dirname(ROOT), "scripts", "version.rb")
  VERSION_TOOL = File.file?(SHARED_VERSION_TOOL) ? SHARED_VERSION_TOOL : File.join(ROOT, "scripts", "version.rb")
  PLUGIN_KEY = "cad_drawer"

  # This list is intentionally explicit. Adding, removing, or renaming a
  # shipped file must be reviewed here before a package can be produced.
  PACKAGE_FILES = [
    "cad_drawer.rb",
    "cad_drawer/face_drafting.rb",
    "cad_drawer/icons/pen_cursor.png",
    "cad_drawer/icons/pencil_cursor.png",
    "cad_drawer/blocks.rb",
    "cad_drawer/symbol_design.rb",
    "cad_drawer/parametric.rb",
    "cad_drawer/workflow.rb",
    "cad_drawer/html/dialog.html",
    "cad_drawer/icons/cad_drawer.pdf",
    "cad_drawer/icons/cad_drawer.svg",
    "cad_drawer/icons/cad_drawer_24.png",
    "cad_drawer/icons/cad_drawer_48.png",
    "cad_drawer/main.rb"
  ].freeze

  PACKAGE_RUBY_FILES = PACKAGE_FILES.select { |path| File.extname(path) == ".rb" }.freeze

  # Store a fixed DOS timestamp in every ZIP entry. ZIP's earliest portable
  # date is 1980; 2020-01-01 is arbitrary, valid, and stable across platforms.
  FIXED_DOS_TIME = 0
  FIXED_DOS_DATE = ((2020 - 1980) << 9) | (1 << 5) | 1

  LOCAL_FILE_SIGNATURE = 0x04034b50
  CENTRAL_FILE_SIGNATURE = 0x02014b50
  END_SIGNATURE = 0x06054b50

  RUBY_22_FORBIDDEN = {
    "safe navigation" => /&\./,
    "squiggly heredoc" => /<<~/,
    "Array#sum" => /\.sum\b/,
    "Numeric#positive?/negative?" => /\.(?:positive|negative)\?/,
    "Enumerable#filter_map" => /\bfilter_map\b/,
    "Hash#transform_values" => /\btransform_values\b/,
    "Object#then/yield_self" => /\.(?:then|yield_self)\b/,
    "Regexp/String#match?" => /\.match\?(?![A-Za-z0-9_])/,
    "Hash#dig" => /\.dig\b/,
    "Comparable#clamp" => /\.clamp\b/,
    "String#delete_prefix/delete_suffix" => /\.delete_(?:prefix|suffix)\b/
  }.freeze

  OLD_CHROMIUM_FORBIDDEN = {
    "arrow function" => /=>/,
    "const declaration" => /\bconst\s+[A-Za-z_$]/,
    "let declaration" => /\blet\s+[A-Za-z_$]/,
    "optional chaining" => /\?\./,
    "spread syntax" => /\.\.\.\s*[A-Za-z_$\[{]/,
    "String#padStart/padEnd" => /\.pad(?:Start|End)\s*\(/,
    # Flexbox gap only landed in Chromium 84; SketchUp 2017 ships 52, so the
    # dialog stylesheet spaces these rows with margins instead.
    "flexbox gap" => /\bgap\s*:\s*[\d.]/
  }.freeze

  COMPATIBILITY_RULE_PROBES = {
    "Regexp/String#match?" => ["value.match? /x/", "value.match?(/x/)"],
    "Hash#dig" => ["hash.dig :key", "hash.dig(:key)"],
    "Comparable#clamp" => ["number.clamp 1, 2", "number.clamp(1, 2)"],
    "spread syntax" => ["function f(...args) {}", "function f(... args) {}"],
    "flexbox gap" => ["display:flex; gap:8px;", ".row { flex-wrap:wrap; gap: 4px }"]
  }.freeze

  class << self
    def metadata
      source = File.read(REGISTRAR)
      version_match = source.match(/^\s*VERSION\s*=\s*"([^"]+)"/)
      build_match = source.match(/^\s*BUILD\s*=\s*(\d+)/)
      raise "VERSION is missing from cad_drawer.rb" unless version_match
      raise "BUILD is missing from cad_drawer.rb" unless build_match

      version = version_match[1]
      build = build_match[1].to_i
      unless version =~ /\A\d+\.\d+\.\d+\z/
        raise "VERSION must use plain semantic versioning (x.y.z): #{version.inspect}"
      end
      raise "BUILD must be a positive integer" unless build > 0

      [version, build]
    end

    def version_tool(*args)
      command = ["ruby", VERSION_TOOL] + args
      output = IO.popen(command, :err => [:child, :out]) { |io| io.read }
      raise "version.rb #{args.join(' ')} failed:\n#{output}" unless $?.success?

      output.strip
    end

    # Every build gets its own build number — but at most once per process, so
    # the determinism check still compares two archives of the same compile.
    def bump_build_once
      return if @build_bumped

      @build_bumped = true
      puts version_tool("bump-build", PLUGIN_KEY)
    end

    def package_path
      version, build = metadata
      File.join(DIST_DIR, "plan-crafter-#{version}-build#{build}.rbz")
    end

    def source_package_files
      paths = ["cad_drawer.rb"]
      Dir.chdir(ROOT) do
        Dir.glob("cad_drawer/**/*", File::FNM_DOTMATCH).each do |path|
          paths << path if File.file?(path)
        end
      end
      paths.sort
    end

    def validate_sources
      actual = source_package_files
      missing = PACKAGE_FILES - actual
      unexpected = actual - PACKAGE_FILES
      problems = []
      problems << "duplicate package paths" unless PACKAGE_FILES.uniq == PACKAGE_FILES
      problems << "missing allowlisted files: #{missing.join(', ')}" unless missing.empty?
      problems << "files require an explicit package decision: #{unexpected.join(', ')}" unless unexpected.empty?
      raise problems.join("\n") unless problems.empty?

      bad_paths = PACKAGE_FILES.reject do |path|
        parts = path.split("/")
        in_scope = path == "cad_drawer.rb" || path.index("cad_drawer/") == 0
        in_scope && !path.start_with?("/") && !parts.include?("..") && !parts.include?(".")
      end
      raise "package path escaped the extension root: #{bad_paths.join(', ')}" unless bad_paths.empty?

      PACKAGE_FILES.each do |path|
        absolute_path = File.join(ROOT, path)
        raise "package entries must not be symlinks: #{path}" if File.symlink?(absolute_path)
        resolved_path = File.realpath(absolute_path)
        root_prefix = ROOT + File::SEPARATOR
        unless resolved_path == ROOT || resolved_path.index(root_prefix) == 0
          raise "package entry resolves outside the extension root: #{path}"
        end
      end

      true
    end

    def test
      test_dir = File.join(ROOT, "test")
      command = [
        RbConfig.ruby,
        "-I#{test_dir}",
        "-EUTF-8:UTF-8",
        "-e",
        'root = ARGV.fetch(0); Dir[File.join(root, "test/*_test.rb")].sort.each { |file| require file }',
        ROOT
      ]
      puts "+ #{command.map { |argument| argument.inspect }.join(' ')}"
      raise "tests failed" unless system(*command)
    end

    def dialog
      node = ENV["NODE"] || "node"
      command = [node, File.join(ROOT, "test", "dialog_smoke.js")]
      puts "+ #{command.map { |argument| argument.inspect }.join(' ')}"
      unless system(*command)
        raise "dialog smoke test failed (Node.js is required for this command)"
      end
    end

    def compatibility
      validate_sources
      failures = []

      COMPATIBILITY_RULE_PROBES.each do |label, samples|
        pattern = RUBY_22_FORBIDDEN[label] || OLD_CHROMIUM_FORBIDDEN[label]
        unless pattern
          failures << "compatibility scanner has no rule for #{label}"
          next
        end
        samples.each do |sample|
          failures << "compatibility scanner missed #{label}: #{sample}" unless sample =~ pattern
        end
      end

      PACKAGE_RUBY_FILES.each do |relative_path|
        path = File.join(ROOT, relative_path)
        puts "Checking Ruby syntax: #{relative_path}"
        failures << "#{relative_path}: syntax check failed" unless system(RbConfig.ruby, "-c", path)

        File.readlines(path).each_with_index do |line, index|
          RUBY_22_FORBIDDEN.each do |label, pattern|
            if line =~ pattern
              failures << "#{relative_path}:#{index + 1}: Ruby 2.2-incompatible #{label}"
            end
          end
        end
      end

      html_path = File.join(ROOT, "cad_drawer/html/dialog.html")
      File.readlines(html_path).each_with_index do |line, index|
        OLD_CHROMIUM_FORBIDDEN.each do |label, pattern|
          if line =~ pattern
            failures << "cad_drawer/html/dialog.html:#{index + 1}: old-Chromium-incompatible #{label}"
          end
        end
      end

      raise failures.join("\n") unless failures.empty?
      puts "Compatibility checks passed with Ruby #{RUBY_VERSION}."
    end

    def write_archive(output_path)
      validate_sources
      archive = String.new.force_encoding(Encoding::BINARY)
      records = []

      PACKAGE_FILES.each do |relative_path|
        name = relative_path.dup.force_encoding(Encoding::BINARY)
        data = File.binread(File.join(ROOT, relative_path))
        crc = Zlib.crc32(data)
        offset = archive.bytesize
        header = [
          LOCAL_FILE_SIGNATURE,
          10, # ZIP 1.0 is sufficient for stored entries.
          0,  # flags
          0,  # compression method: store
          FIXED_DOS_TIME,
          FIXED_DOS_DATE,
          crc,
          data.bytesize,
          data.bytesize,
          name.bytesize,
          0   # extra field length
        ].pack("VvvvvvVVVvv")
        archive << header << name << data
        records << [name, crc, data.bytesize, offset]
      end

      central_offset = archive.bytesize
      records.each do |name, crc, size, offset|
        header = [
          CENTRAL_FILE_SIGNATURE,
          20, # creator version; host OS 0 keeps attributes platform-neutral.
          10,
          0,
          0,
          FIXED_DOS_TIME,
          FIXED_DOS_DATE,
          crc,
          size,
          size,
          name.bytesize,
          0, # extra field length
          0, # comment length
          0, # disk number
          0, # internal attributes
          0, # external attributes
          offset
        ].pack("VvvvvvvVVVvvvvvVV")
        archive << header << name
      end

      central_size = archive.bytesize - central_offset
      archive << [
        END_SIGNATURE,
        0,
        0,
        records.length,
        records.length,
        central_size,
        central_offset,
        0
      ].pack("VvvvvVVv")

      FileUtils.mkdir_p(File.dirname(output_path))
      File.open(output_path, "wb") { |file| file.write(archive) }
      output_path
    end

    def archive_entries(path)
      data = File.binread(path)
      offset = 0
      local_entries = []

      loop do
        raise "truncated ZIP before central directory" if offset + 4 > data.bytesize
        signature = data[offset, 4].unpack("V")[0]
        break if signature == CENTRAL_FILE_SIGNATURE
        raise "unexpected ZIP signature at byte #{offset}" unless signature == LOCAL_FILE_SIGNATURE
        raise "truncated local ZIP header" if offset + 30 > data.bytesize

        fields = data[offset, 30].unpack("VvvvvvVVVvv")
        version_needed = fields[1]
        flags = fields[2]
        method = fields[3]
        dos_time = fields[4]
        dos_date = fields[5]
        crc = fields[6]
        compressed_size = fields[7]
        size = fields[8]
        name_length = fields[9]
        extra_length = fields[10]
        name_offset = offset + 30
        name = data[name_offset, name_length]
        payload_offset = name_offset + name_length + extra_length
        payload = data[payload_offset, compressed_size]

        raise "unexpected ZIP version for #{name}" unless version_needed == 10
        raise "unsupported flags for #{name}" unless flags == 0
        raise "unexpected compression method for #{name}" unless method == 0
        raise "non-deterministic timestamp for #{name}" unless dos_time == FIXED_DOS_TIME && dos_date == FIXED_DOS_DATE
        raise "unexpected local extra field for #{name}" unless extra_length == 0
        raise "truncated name for local ZIP entry" unless name && name.bytesize == name_length
        raise "size mismatch for #{name}" unless compressed_size == size && payload && payload.bytesize == size
        raise "CRC mismatch for #{name}" unless Zlib.crc32(payload) == crc

        local_entries << {
          "name" => name,
          "crc" => crc,
          "size" => size,
          "offset" => offset,
          "data" => payload
        }
        offset = payload_offset + compressed_size
      end

      central_offset = offset
      central_entries = []
      loop do
        raise "truncated ZIP central directory" if offset + 4 > data.bytesize
        signature = data[offset, 4].unpack("V")[0]
        break if signature == END_SIGNATURE
        raise "unexpected central ZIP signature at byte #{offset}" unless signature == CENTRAL_FILE_SIGNATURE
        raise "truncated central ZIP header" if offset + 46 > data.bytesize

        fields = data[offset, 46].unpack("VvvvvvvVVVvvvvvVV")
        version_made = fields[1]
        version_needed = fields[2]
        flags = fields[3]
        method = fields[4]
        dos_time = fields[5]
        dos_date = fields[6]
        crc = fields[7]
        compressed_size = fields[8]
        size = fields[9]
        name_length = fields[10]
        extra_length = fields[11]
        comment_length = fields[12]
        disk_number = fields[13]
        internal_attributes = fields[14]
        external_attributes = fields[15]
        local_offset = fields[16]
        name = data[offset + 46, name_length]
        raise "truncated name for central ZIP entry" unless name && name.bytesize == name_length

        expected = local_entries[central_entries.length]
        raise "central entry has no matching local entry: #{name}" unless expected
        stable_metadata = version_made == 20 && version_needed == 10 &&
                          flags == 0 && method == 0 &&
                          dos_time == FIXED_DOS_TIME && dos_date == FIXED_DOS_DATE &&
                          extra_length == 0 && comment_length == 0 && disk_number == 0 &&
                          internal_attributes == 0 && external_attributes == 0
        raise "unexpected central metadata for #{name}" unless stable_metadata
        matching_entry = expected["name"] == name && expected["crc"] == crc &&
                         expected["size"] == compressed_size && compressed_size == size &&
                         expected["offset"] == local_offset
        raise "central/local metadata mismatch for #{name}" unless matching_entry

        central_entries << name
        offset += 46 + name_length + extra_length + comment_length
      end

      raise "truncated ZIP end record" if offset + 22 > data.bytesize
      ending = data[offset, 22].unpack("VvvvvVVv")
      disk_number = ending[1]
      central_disk_number = ending[2]
      disk_entry_count = ending[3]
      entry_count = ending[4]
      recorded_central_size = ending[5]
      recorded_central_offset = ending[6]
      comment_length = ending[7]
      raise "multi-disk ZIPs are not allowed" unless disk_number == 0 && central_disk_number == 0
      raise "ZIP entry-count mismatch" unless disk_entry_count == entry_count && entry_count == central_entries.length
      raise "ZIP central-offset mismatch" unless recorded_central_offset == central_offset
      raise "ZIP central-size mismatch" unless recorded_central_size == offset - central_offset
      raise "unexpected ZIP comment or trailing data" unless comment_length == 0 && offset + 22 == data.bytesize
      local_names = local_entries.map { |entry| entry["name"] }
      raise "local/central entry mismatch" unless local_names == central_entries

      local_entries
    end

    def verify_package(path)
      raise "package does not exist: #{path}" unless File.file?(path)
      entries = archive_entries(path)
      names = entries.map { |entry| entry["name"] }
      raise "package contents differ from the allowlist" unless names == PACKAGE_FILES
      entries.each do |entry|
        source = File.binread(File.join(ROOT, entry["name"]))
        raise "archived bytes differ from source: #{entry['name']}" unless entry["data"] == source
      end
      puts "Verified #{path}: #{entries.length} allowlisted files."
      true
    end

    def package
      bump_build_once
      output = package_path
      write_archive(output)
      verify_package(output)
      version, build = metadata
      puts "Built Plan Crafter #{version} (build #{build}): #{output}"
      output
    end

    # A package that is going to the Extension Warehouse. The gate refuses a
    # version already recorded in ../scripts/released/cad_drawer.txt — one
    # published version is one artifact, never a second upload of the same
    # number — and the version is recorded once the archive verifies.
    def release
      puts version_tool("gate", PLUGIN_KEY)
      output = package
      version, _build = metadata
      puts version_tool("publish", PLUGIN_KEY)
      puts "Upload #{output} and type EXACTLY #{version} into the Warehouse form."
      output
    end

    def determinism
      expected = package
      expected_digest = Digest::SHA256.file(expected).hexdigest
      Dir.mktmpdir("cad-drawer-package") do |dir|
        comparison = File.join(dir, File.basename(expected))
        write_archive(comparison)
        verify_package(comparison)
        actual_digest = Digest::SHA256.file(comparison).hexdigest
        unless actual_digest == expected_digest
          raise "package is not reproducible: #{expected_digest} != #{actual_digest}"
        end
      end
      puts "Deterministic SHA-256: #{expected_digest}"
      expected_digest
    end

    def ci
      compatibility
      test
      dialog
      determinism
    end

    def usage
      <<-USAGE
Usage: ruby Rakefile COMMAND

Commands:
  test              Run the unit tests.
  dialog            Run the dependency-free dialog smoke test (requires Node.js).
  compatibility     Check shipped Ruby and dialog code for minimum-version hazards.
  package           Build and validate dist/plan-crafter-VERSION-buildN.rbz.
  release           Package for the Extension Warehouse: refuse a version that
                    has already been released, then record this one.
  verify_package    Validate the current VERSION package without rebuilding it.
  determinism       Rebuild the package and verify byte-for-byte reproducibility.
  ci                Run compatibility, tests, packaging, and reproducibility checks.

Every command that builds bumps BUILD (once per run) through
../scripts/version.rb. Only `release` consumes a VERSION.
      USAGE
    end

    def run(command)
      case command
      when "test" then test
      when "dialog" then dialog
      when "compatibility" then compatibility
      when "package" then package
      when "release" then release
      when "verify_package" then verify_package(package_path)
      when "determinism" then determinism
      when "ci" then ci
      when "help", "-h", "--help" then puts usage
      else
        warn "Unknown command: #{command}"
        warn usage
        exit 2
      end
    end
  end
end

# Rake is optional. These definitions are evaluated only when this file is
# loaded by the rake executable.
if defined?(Rake::DSL)
  extend Rake::DSL

  desc "Run the unit tests"
  task(:test) { CadDrawerTooling.test }

  desc "Run the dialog smoke test (requires Node.js)"
  task(:dialog) { CadDrawerTooling.dialog }

  desc "Check Ruby 2.2 and old-Chromium compatibility of shipped files"
  task(:compatibility) { CadDrawerTooling.compatibility }

  desc "Build and validate the deterministic RBZ package"
  task(:package) { CadDrawerTooling.package }

  desc "Package for the Warehouse, refusing an already-released version"
  task(:release) { CadDrawerTooling.release }

  desc "Validate the current RBZ package"
  task(:verify_package) { CadDrawerTooling.verify_package(CadDrawerTooling.package_path) }

  desc "Verify byte-for-byte reproducible packaging"
  task(:determinism) { CadDrawerTooling.determinism }

  desc "Run all CI checks"
  task(:ci) { CadDrawerTooling.ci }

  task(:default => :test)
end

CadDrawerTooling.run(ARGV.shift || "test") if __FILE__ == $PROGRAM_NAME
