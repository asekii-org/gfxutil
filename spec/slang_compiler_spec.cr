require "spec"
require "digest/sha256"
require "../src/gfxutil/gl/slang_compiler"

private alias Compiler = GfxUtil::GL::SlangCompiler

private def in_folder(&)
  folder = File.tempname("slangc")
  Dir.mkdir_p(folder)
  begin
    yield folder
  ensure
    FileUtils.rm_rf(folder)
  end
end

private def with_env(values : Hash(String, String?), &)
  before = values.keys.to_h { |name| {name, ENV[name]?} }
  values.each { |name, value| ENV[name] = value }
  begin
    yield
  ensure
    before.each { |name, value| ENV[name] = value }
  end
end

private def program(*parts : String) : String
  path = File.join(*parts)
  Dir.mkdir_p(File.dirname(path))
  File.write(path, "#!/bin/sh\n", perm: 0o755)
  path
end

private def archive(folder : String) : Compiler::Archive
  source = File.join(folder, "source")
  program(source, "bin", "slangc")
  program(source, "lib", "libslang-compiler.so.0.#{Compiler::VERSION}")
  program(source, "lib", "libslang-glsl-module-#{Compiler::VERSION}.so")
  File.write(File.join(source, "LICENSE"), "license")
  Dir.mkdir_p(File.join(source, "LICENSES"))
  Dir.mkdir_p(File.join(source, "third-party-notices"))
  file = File.join(folder, "slang.tar.gz")
  Process.run("tar", ["-czf", file, "-C", source] + Dir.children(source)).success?.should be_true
  Compiler::Archive.new("file://#{file}", Digest::SHA256.new.file(file).hexfinal)
end

describe GfxUtil::GL::SlangCompiler do
  it "prefers SLANGC, then the downloaded copy, then PATH" do
    in_folder do |folder|
      named = program(folder, "named", "slangc")
      kept = program(folder, "cache", "gfxutil", "slangc", Compiler::VERSION, "bin", "slangc")
      on_path = program(folder, "path", "slangc")
      with_env({"SLANGC" => named, "XDG_CACHE_HOME" => File.join(folder, "cache"), "PATH" => File.dirname(on_path)}) do
        Compiler.path.should eq named
        ENV["SLANGC"] = ""
        Compiler.path.should eq kept
        File.delete(kept)
        Compiler.path.should eq on_path
      end
    end
  end

  it "raises when there is no compiler, without downloading one" do
    in_folder do |folder|
      with_env({"SLANGC" => nil, "XDG_CACHE_HOME" => folder, "PATH" => folder}) do
        Compiler.path?.should be_nil
        expect_raises(Compiler::Error, "slangc not found") { Compiler.path }
        Dir.children(folder).should be_empty
      end
    end
  end

  it "raises when SLANGC names no program" do
    with_env({"SLANGC" => "/nonexistent/slangc"} of String => String?) do
      expect_raises(Compiler::Error, "SLANGC names no program: /nonexistent/slangc") { Compiler.path? }
    end
  end

  it "unpacks an archive with its licenses" do
    in_folder do |folder|
      target = File.join(folder, "cache", "slangc")
      path = Compiler.fetch(archive(folder), target)
      path.should eq File.join(target, "bin", "slangc")
      File::Info.executable?(path).should be_true
      File.read(File.join(target, "share", "licenses", "slang", "LICENSE")).should eq "license"
      Dir.children(File.join(folder, "cache")).sort!.should eq ["slangc", "slangc.lock"]
    end
  end

  it "installs nothing when the checksum is wrong" do
    in_folder do |folder|
      target = File.join(folder, "cache", "slangc")
      wrong = Compiler::Archive.new(archive(folder).url, "0" * 64)
      expect_raises(Compiler::Error, "checksum is") { Compiler.fetch(wrong, target) }
      Dir.children(File.join(folder, "cache")).should eq ["slangc.lock"]
    end
  end

  it "says why a download failed" do
    in_folder do |folder|
      missing = Compiler::Archive.new("file://#{folder}/missing.tar.gz", "")
      expect_raises(Compiler::Error, "its download failed: curl") { Compiler.fetch(missing, File.join(folder, "slangc")) }
    end
  end
end
