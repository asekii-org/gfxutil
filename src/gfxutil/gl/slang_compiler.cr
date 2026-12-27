require "file_utils"

# Finds the Slang compiler, `slangc`, and downloads the release this shard is
# tested with.
#
# `.path` looks at `SLANGC`, beside the running program, at the downloaded copy
# and on `PATH`, in this order.
#
# ```
# require "gfxutil/gl/slang_compiler"
#
# GfxUtil::GL::SlangCompiler.path # => "/usr/bin/slangc"
# ```
module GfxUtil::GL::SlangCompiler
  # Raised when there is no compiler, or its download fails.
  class Error < Exception
  end

  # Release that `.download` fetches.
  VERSION = "2026.24.2"

  # :nodoc:
  record Archive, url : String, sha256 : String

  # :nodoc:
  RELEASES = "https://github.com/shader-slang/slang/releases/download"

  # :nodoc:
  # Official build for this platform, nil where there is none.
  ARCHIVE = {% if flag?(:linux) && flag?(:gnu) && flag?(:x86_64) %}
              Archive.new("#{RELEASES}/v#{VERSION}/slang-#{VERSION}-linux-x86_64-glibc-2.28.tar.gz",
                "043e3a4e6ad9a22354e4eb7f4ee4738557f65c49bf6174d22b5369d45707c633")
            {% elsif flag?(:linux) && flag?(:gnu) && flag?(:aarch64) %}
              Archive.new("#{RELEASES}/v#{VERSION}/slang-#{VERSION}-linux-aarch64-glibc-2.28.tar.gz",
                "fd9cd662183037efcd58c477d2d72c946c9063faaff35d5f06c6ab8acb7a39ee")
            {% else %}
              nil
            {% end %}

  # What GLSL output needs. Without the GLSL module, slangc rebuilds it on its
  # first run, or on every run where it cannot write to its folder.
  private PROGRAM = {"bin/slangc", "lib/libslang-compiler.so.0.#{VERSION}", "lib/libslang-glsl-module-#{VERSION}.so"}

  private LICENSES = {"LICENSE", "LICENSES", "third-party-notices"}

  # Returns the path of the compiler. Raises `Error` when there is none, or
  # when `SLANGC` names one that does not exist. Never downloads.
  def self.path : String
    path? || raise Error.new("slangc not found; install the Slang compiler or set SLANGC")
  end

  # Returns the path of the compiler, nil when there is none. Raises `Error`
  # when `SLANGC` names one that does not exist.
  def self.path? : String?
    if name = ENV["SLANGC"]?.presence
      return Process.find_executable(name) || raise Error.new("SLANGC names no program: #{name}")
    end
    beside = Process.executable_path.try { |program| File.join(File.dirname(program), "slangc") }
    {beside, File.join(folder, "bin", "slangc")}.each do |file|
      return file if file && File.file?(file) && File::Info.executable?(file)
    end
    Process.find_executable("slangc")
  end

  # Returns the path of the downloaded compiler, after fetching it when it is
  # not there yet: about 30 MB from GitHub, kept in
  # `$XDG_CACHE_HOME/gfxutil/slangc`. Needs `curl`, `tar` and `sha256sum`.
  # Raises `Error` when that fails, or when there is no build for this platform.
  def self.download : String
    archive = ARCHIVE || raise Error.new("no Slang build to download for this platform; install the Slang compiler or set SLANGC")
    fetch(archive, folder)
  end

  # Copies the downloaded compiler to `bin`, `lib` and `share/licenses/slang`
  # in the folder *prefix*, downloading it first if needed. A program in
  # `PREFIX/bin` finds it there. Returns the path of the copy.
  def self.install(prefix : String | ::Path) : String
    source = ::Path[download].parent.parent
    Dir.glob(source.join("**", "*").to_s) do |file|
      next unless File.file?(file)
      target = ::Path[prefix].join(::Path[file].relative_to(source))
      Dir.mkdir_p(target.parent)
      File.delete?(target)
      File.copy(file, target)
    end
    ::Path[prefix].join("bin", "slangc").to_s
  end

  # :nodoc:
  # Unpacks *archive* to *folder* unless it is there. Builds running at the same
  # time wait for the first one's download.
  def self.fetch(archive : Archive, folder : String) : String
    program = File.join(folder, "bin", "slangc")
    return program if File.file?(program)
    Dir.mkdir_p(File.dirname(folder))
    File.open("#{folder}.lock", "w") do |lock|
      lock.flock_exclusive
      unpack(archive, folder) unless File.file?(program)
    end
    program
  end

  private def self.unpack(archive : Archive, folder : String) : Nil
    temp = "#{folder}.#{Process.pid}"
    file = File.join(temp, "slang.tar.gz")
    Dir.mkdir_p(temp)
    # Not on stdout: that is the result of the `GL.slang` macro.
    STDERR.puts "slang: downloading #{archive.url}"
    run("curl", "--fail", "--location", "--silent", "--show-error", "--connect-timeout", "20", "--retry", "2",
      "--output", file, archive.url)
    sum = run("sha256sum", file).split.first?
    raise Error.new("#{archive.url}: checksum is #{sum}, not #{archive.sha256}") unless sum == archive.sha256

    run("tar", "-xzf", file, "-C", temp, *PROGRAM, *LICENSES)
    File.delete(file)
    licenses = File.join(temp, "share", "licenses", "slang")
    Dir.mkdir_p(licenses)
    LICENSES.each { |name| File.rename(File.join(temp, name), File.join(licenses, name)) }
    FileUtils.rm_rf(folder)
    File.rename(temp, folder)
  rescue ex : IO::Error
    raise Error.new("no slangc, and its download failed: #{ex.message}", ex)
  ensure
    FileUtils.rm_rf(temp) if temp
  end

  private def self.run(command : String, *args : String) : String
    output = IO::Memory.new
    error = IO::Memory.new
    status = Process.run(command, args.to_a, output: output, error: error)
    raise Error.new("no slangc, and its download failed: #{command}: #{error.to_s.strip}") unless status.success?
    output.to_s
  end

  private def self.folder : String
    cache = ENV["XDG_CACHE_HOME"]?.presence || ::Path.home.join(".cache").to_s
    File.join(cache, "gfxutil", "slangc", VERSION)
  end
end
