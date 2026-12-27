# Puts the Slang compiler into PREFIX/bin and PREFIX/lib, for a program that
# compiles shaders while it runs:
#
#   crystal run lib/gfxutil/tools/slangc.cr -- PREFIX
require "../src/gfxutil/gl/slang_compiler"

abort "usage: slangc.cr PREFIX" unless ARGV.size == 1
begin
  puts GfxUtil::GL::SlangCompiler.install(ARGV[0])
rescue ex : GfxUtil::GL::SlangCompiler::Error
  abort "slang: #{ex.message}"
end
