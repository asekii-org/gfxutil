# :nodoc:
# Compile-time helper of `GL.slang`, run by the macro through
# `run`: compiles one Slang entry point to GLSL 4.30 core with `slangc` and
# prints the source as a Crystal string literal.
#
# Arguments: caller directory, module path (relative to it), entry point,
# preprocessor defines (`NAME` or `NAME=VALUE`, space separated in one argument). `SLANGC` names the compiler,
# default `slangc` on PATH. Results are cached under
# `$XDG_CACHE_HOME/gfxutil/slang` (default `~/.cache/gfxutil/slang`), keyed by
# the arguments, the compiler binary and every `.slang` file in the module's
# directory.
module GfxUtil::GL::Slangc
  # Vulkan-flavored GLSL that slangc emits, and its OpenGL 4.30 form.
  REWRITES = {
    "gl_VertexIndex - gl_BaseVertex"     => "gl_VertexID",
    "gl_InstanceIndex - gl_BaseInstance" => "gl_InstanceID",
  }

  # Lines slangc emits that OpenGL 4.30 does not need.
  DROPPED = {"#extension GL_ARB_shader_draw_parameters : require"}

  VERSION = "#version 430 core"

  FNV_OFFSET = 0xcbf29ce484222325_u64
  FNV_PRIME  =      0x100000001b3_u64

  def self.main(args : Array(String)) : Nil
    abort "usage: slangc.cr DIR PATH ENTRY [DEFINE...]" if args.size < 3
    dir, path, entry = args[0], args[1], args[2]
    defines = args[3]?.try(&.split) || [] of String
    source = File.expand_path(path, dir)
    abort "slang: no such file: #{source}" unless File.file?(source)
    compiler = Process.find_executable(ENV["SLANGC"]? || "slangc")
    abort "slang: slangc not found; install the Slang compiler or set SLANGC" unless compiler

    cache = File.join(ENV["XDG_CACHE_HOME"]? || File.join(Path.home.to_s, ".cache"), "gfxutil", "slang")
    file = File.join(cache, "#{key(compiler, source, entry, defines).to_s(16)}.glsl")
    glsl = File.exists?(file) ? File.read(file) : compile(compiler, source, entry, defines).tap { |text| store(file, text) }
    print glsl.inspect
  end

  # Returns the FNV-1a hash of the inputs that decide the output.
  private def self.key(compiler : String, source : String, entry : String, defines : Array(String)) : UInt64
    info = File.info(compiler)
    hash = FNV_OFFSET
    feed = ->(text : String) do
      text.each_byte { |byte| hash = (hash ^ byte) &* FNV_PRIME }
      hash = (hash ^ 0_u8) &* FNV_PRIME
    end
    feed.call(compiler)
    feed.call("#{info.size} #{info.modification_time.to_unix_ns}")
    feed.call(source)
    feed.call(entry)
    defines.each { |define| feed.call(define) }
    Dir.glob(File.join(Path[source].parent.to_s, "**", "*.slang")).sort!.each do |module_file|
      feed.call(module_file)
      feed.call(File.read(module_file))
    end
    hash
  end

  private def self.compile(compiler : String, source : String, entry : String, defines : Array(String)) : String
    # Without `-o`, slangc prints text targets; `-o -` names a file `-`.
    args = [source, "-target", "glsl", "-profile", "glsl_430", "-line-directive-mode", "none",
            "-I", Path[source].parent.to_s, "-entry", entry]
    defines.each { |define| args << "-D#{define}" }
    output = IO::Memory.new
    error = IO::Memory.new
    status = Process.run(compiler, args, output: output, error: error)
    abort "slang: #{source} (#{entry}):\n#{error}" unless status.success?
    abort "slang: #{source} (#{entry}): #{compiler} printed no GLSL\n#{error}" if output.empty?
    fixup(output.to_s, source, entry)
  end

  # Returns slangc's GLSL as OpenGL 4.30 core source.
  private def self.fixup(glsl : String, source : String, entry : String) : String
    String.build do |io|
      glsl.each_line do |line|
        next if DROPPED.includes?(line.strip)
        if line.starts_with?("#version ")
          io << VERSION << '\n'
          next
        end
        REWRITES.each { |from, to| line = line.gsub(from, to) }
        if line.includes?("gl_VertexIndex") || line.includes?("gl_InstanceIndex") || line.includes?("gl_Base")
          abort "slang: #{source} (#{entry}): no OpenGL form for: #{line.strip}"
        end
        io << line << '\n'
      end
    end
  end

  private def self.store(file : String, text : String) : Nil
    Dir.mkdir_p(Path[file].parent)
    temp = "#{file}.#{Process.pid}"
    File.write(temp, text)
    File.rename(temp, file)
  end
end

GfxUtil::GL::Slangc.main(ARGV)
