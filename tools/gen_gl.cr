# Writes src/gfxutil/gl/api.cr from the Khronos registry (tools/gl.xml.gz,
# OpenGL-Registry xml/gl.xml): the constants and commands of the features in
# FEATURES and the extensions in EXTENSIONS, a method per command that calls
# the function pointer `GL.load` stored. Run from the repository root with
# `crystal run tools/gen_gl.cr`.
require "xml"
require "compress/gzip"

REGISTRY = "tools/gl.xml.gz"
OUT      = "src/gfxutil/gl/api.cr"

# API name => {highest version, profile (nil: no profile removals)}.
FEATURES = {
  "gl"    => {"4.6", "core"},
  "gles2" => {"3.2", nil},
}

EXTENSIONS = %w(
  GL_KHR_debug
  GL_EXT_buffer_storage
  GL_EXT_copy_image
  GL_OES_copy_image
  GL_OES_EGL_image
  GL_EXT_EGL_image_storage
  GL_EXT_texture_format_BGRA8888
  GL_EXT_texture_filter_anisotropic
)

# Registry type => {Crystal type in the C call, parameter restriction, conversion}.
# A nil restriction keeps the call type; conversions get the argument name.
SCALARS = {
  "GLenum"         => {"UInt32", "Int", ".to_u32!"},
  "GLbitfield"     => {"UInt32", "Int", ".to_u32!"},
  "GLuint"         => {"UInt32", "Int", ".to_u32!"},
  "GLint"          => {"Int32", "Int", ".to_i32!"},
  "GLsizei"        => {"Int32", "Int", ".to_i32!"},
  "GLbyte"         => {"Int8", "Int", ".to_i8!"},
  "GLubyte"        => {"UInt8", "Int", ".to_u8!"},
  "GLshort"        => {"Int16", "Int", ".to_i16!"},
  "GLushort"       => {"UInt16", "Int", ".to_u16!"},
  "GLhalf"         => {"UInt16", "Int", ".to_u16!"},
  "GLfixed"        => {"Int32", "Int", ".to_i32!"},
  "GLclampx"       => {"Int32", "Int", ".to_i32!"},
  "GLint64"        => {"Int64", "Int", ".to_i64!"},
  "GLint64EXT"     => {"Int64", "Int", ".to_i64!"},
  "GLuint64"       => {"UInt64", "Int", ".to_u64!"},
  "GLuint64EXT"    => {"UInt64", "Int", ".to_u64!"},
  "GLintptr"       => {"LibC::SSizeT", "Int", ".to_i64!"},
  "GLsizeiptr"     => {"LibC::SSizeT", "Int", ".to_i64!"},
  "GLfloat"        => {"Float32", "Float", ".to_f32"},
  "GLclampf"       => {"Float32", "Float", ".to_f32"},
  "GLdouble"       => {"Float64", "Float", ".to_f64"},
  "GLclampd"       => {"Float64", "Float", ".to_f64"},
  "GLboolean"      => {"UInt8", "Bool", " ? 1_u8 : 0_u8"},
  "GLsync"         => {"Void*", nil, ""},
  "GLeglImageOES"  => {"Void*", nil, ""},
  "GLDEBUGPROC"    => {"Void*", nil, ""},
  "GLDEBUGPROCKHR" => {"Void*", nil, ""},
}

# Element types of pointers.
POINTEES = {
  "GLchar" => "UInt8", "GLcharARB" => "UInt8", "GLvoid" => "Void", "void" => "Void",
}

VENDORS = %w(ARB EXT KHR OES NV AMD INTEL MESA APPLE ANGLE QCOM IMG ARM OVR)

KEYWORDS = %w(abstract alias annotation as asm begin break case class def do else elsif end
  ensure enum extend false for fun if in include instance_sizeof is_a? lib macro module next nil
  of out pointerof private protected require rescue return select self sizeof struct super then
  true type typeof uninitialized union unless until verbatim when while with yield)

record Param, name : String, base : String, pointers : Int32
record Command, name : String, ret : Param, params : Array(Param)

def snake(word : String) : String
  s = word.gsub(/([A-Z]+)([A-Z][a-z])/, "\\1_\\2").gsub(/([a-z])([A-Z])/, "\\1_\\2").gsub(/(\d)([A-Z][a-z])/, "\\1_\\2")
  s.downcase
end

def method_name(c_name : String) : String
  base = c_name.lchop("gl")
  vendor = VENDORS.find { |v| base.ends_with?(v) && base.size > v.size }
  name = vendor ? "#{snake(base.rchop(vendor))}_#{vendor.downcase}" : snake(base)
  KEYWORDS.includes?(name) ? "#{name}_" : name
end

def param_name(name : String) : String
  n = snake(name)
  KEYWORDS.includes?(n) ? "#{n}_" : n
end

def enum_name(name : String) : String
  n = name.lchop("GL_")
  n[0].ascii_letter? ? n : name
end

def element_type(base : String) : String
  POINTEES[base]? || SCALARS[base]?.try(&.[0]) || abort "unknown GL type #{base}"
end

def c_type(p : Param) : String
  return element_type(p.base) if p.pointers == 0
  t = element_type(p.base)
  p.pointers.times { t = "Pointer(#{t})" }
  t
end

def parse_param(node : XML::Node) : Param
  name = ""
  base = nil
  node.children.each do |c|
    case c.name
    when "ptype" then base = c.content
    when "name"  then name = c.content
    end
  end
  text = node.content
  base ||= text.includes?("void") ? "void" : abort "no type in #{text}"
  Param.new(name, base, text.count('*'))
end

def parse(xml : XML::Node)
  commands = {} of String => Command
  xml.xpath_nodes("/registry/commands/command").each do |node|
    proto = parse_param(node.xpath_node("proto").not_nil!)
    params = node.xpath_nodes("param").map { |p| parse_param(p) }
    commands[proto.name] = Command.new(proto.name, proto, params)
  end
  values = {} of String => {String, String?}
  xml.xpath_nodes("/registry/enums/enum").each do |node|
    name = node["name"]
    api = node["api"]?
    next if api && !FEATURES.has_key?(api) && api != "gl"
    next if values.has_key?(name) && api != "gl"
    values[name] = {node["value"], node["type"]?}
  end
  {commands, values}
end

def version_ok?(number : String, max : String) : Bool
  a = number.split('.').map(&.to_i)
  b = max.split('.').map(&.to_i)
  (a <=> b) <= 0
end

# Names (commands, enums) the selected features and extensions require.
def required(xml : XML::Node) : {Set(String), Set(String)}
  cmds = Set(String).new
  enums = Set(String).new
  removed_cmds = Set(String).new
  removed_enums = Set(String).new
  FEATURES.each do |api, (max, profile)|
    api_cmds = Set(String).new
    api_enums = Set(String).new
    xml.xpath_nodes("/registry/feature[@api='#{api}']").each do |f|
      next unless version_ok?(f["number"], max)
      f.xpath_nodes("require").each do |r|
        next if (p = r["profile"]?) && p != profile
        r.xpath_nodes("command").each { |c| api_cmds << c["name"] }
        r.xpath_nodes("enum").each { |e| api_enums << e["name"] }
      end
      f.xpath_nodes("remove").each do |r|
        next unless profile && r["profile"]? == profile
        r.xpath_nodes("command").each { |c| api_cmds.delete(c["name"]) }
        r.xpath_nodes("enum").each { |e| api_enums.delete(e["name"]) }
      end
    end
    cmds.concat(api_cmds)
    enums.concat(api_enums)
  end
  EXTENSIONS.each do |ext|
    node = xml.xpath_node("/registry/extensions/extension[@name='#{ext}']") || abort "no extension #{ext}"
    node.xpath_nodes("require").each do |r|
      next if (api = r["api"]?) && !FEATURES.has_key?(api)
      r.xpath_nodes("command").each { |c| cmds << c["name"] }
      r.xpath_nodes("enum").each { |e| enums << e["name"] }
    end
  end
  {cmds, enums}
end

def constant(name : String, value : String, type : String?) : String
  v = value.downcase.starts_with?("0x") ? "0x#{value[2..].upcase}" : value
  suffix = case type
           when "ull" then "_u64"
           else            value.starts_with?('-') ? "_i32" : "_u32"
           end
  "  #{enum_name(name)} = #{v}#{suffix}"
end

def gen_method(io : IO, cmd : Command, index : Int32) : Nil
  args = cmd.params.map do |p|
    name = param_name(p.name)
    if p.pointers > 0
      t = c_type(p)
      restriction = t == "Pointer(Void)" ? "Pointer?" : "#{t}?"
      conv = t == "Pointer(Void)" ? "(#{name} ? #{name}.as(Void*) : Pointer(Void).null)" : "(#{name} || #{t}.null)"
      {name, restriction, conv, t}
    else
      call, restriction, conv = SCALARS[p.base]? || abort "unknown GL type #{p.base} in #{cmd.name}"
      {name, restriction || call, "#{name}#{conv}", call}
    end
  end
  ret = cmd.ret
  ret_call = ret.pointers > 0 ? c_type(ret) : (ret.base == "void" ? "Nil" : SCALARS[ret.base][0])
  ret_type = ret.base == "GLboolean" && ret.pointers == 0 ? "Bool" : ret_call
  ret_call = "Nil" if ret_call == "Void"
  ret_type = "Nil" if ret_type == "Void"
  proc_types = (args.map(&.[3]) + [ret_call]).join(", ")
  call = "Proc(#{proc_types}).new(@@procs[#{index}], Pointer(Void).null).call(#{args.map(&.[2]).join(", ")})"
  call = "#{call} != 0" if ret_type == "Bool"
  io << "\n  # Calls `" << cmd.name << "`.\n"
  io << "  @[AlwaysInline]\n"
  io << "  def self." << method_name(cmd.name)
  io << '(' << args.map { |a| "#{a[0]} : #{a[1]}" }.join(", ") << ')' unless args.empty?
  io << " : " << ret_type << '\n'
  io << "    " << call << '\n'
  io << "  end\n"
end

xml = File.open(REGISTRY) { |f| Compress::Gzip::Reader.open(f) { |gz| XML.parse(gz.gets_to_end) } }
commands, values = parse(xml)
cmds, enums = required(xml)
list = cmds.to_a.sort.map { |n| commands[n]? || abort "no command #{n}" }

names = list.map { |c| method_name(c.name) }
if (dup = names.tally.find { |_, n| n > 1 })
  abort "two commands named #{dup[0]}"
end

File.open(OUT, "w") do |io|
  io << "# Generated by tools/gen_gl.cr from " << REGISTRY << " (do not edit): "
  io << FEATURES.map { |api, (v, p)| "#{api} #{v}#{p ? " #{p}" : ""}" }.join(", ")
  io << ", " << EXTENSIONS.join(", ") << ".\n"
  io << "module GfxUtil::GL\n"
  enums.to_a.sort.each do |name|
    value, type = values[name]? || abort "no enum #{name}"
    io << constant(name, value, type) << '\n'
  end
  io << "\n  # The GL commands `.load` fills.\n"
  io << "  enum Command : UInt16\n"
  list.each { |c| io << "    " << c.name.lchop("gl") << '\n' }
  io << "  end\n\n"
  io << "  # :nodoc:\n"
  io << "  NAMES = StaticArray[\n"
  list.each { |c| io << "    \"" << c.name << "\",\n" }
  io << "  ]\n"
  list.each_with_index { |c, i| gen_method(io, c, i) }
  io << "end\n"
end

puts "#{OUT}: #{list.size} commands, #{enums.size} constants"
system("crystal", ["tool", "format", OUT]) || abort "crystal tool format failed"
