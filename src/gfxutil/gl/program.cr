module GfxUtil::GL
  # A linked GL program from GLSL sources. Needs the context current that
  # made it.
  #
  # ```
  # program = GL::Program.new(vertex: VERTEX, fragment: FRAGMENT)
  # program.use
  # GL.uniform1i(program.uniform("atlas"), 0)
  # ```
  class Program
    # Shader stages by source keyword.
    private STAGES = {vertex: VERTEX_SHADER, fragment: FRAGMENT_SHADER, compute: COMPUTE_SHADER}

    # The GL program name.
    getter id : UInt32
    @uniforms = {} of String => Int32

    # Compiles the given stages and links them. Raises `Error` with
    # the GL log when a stage does not compile or the program does not link.
    def initialize(vertex : String? = nil, fragment : String? = nil, compute : String? = nil)
      sources = {vertex: vertex, fragment: fragment, compute: compute}
      @id = GL.create_program
      shaders = [] of UInt32
      begin
        STAGES.each do |stage, kind|
          next unless source = sources[stage]
          shader = Program.compile(kind, source, stage)
          shaders << shader
          GL.attach_shader(@id, shader)
        end
        raise Error.new("GL: program without shaders") if shaders.empty?
        GL.link_program(@id)
        ok = 0
        GL.get_programiv(@id, LINK_STATUS, pointerof(ok))
        raise Error.new("GL: link failed: #{Program.log(@id, program: true)}") if ok == 0
      rescue ex
        GL.delete_program(@id)
        raise ex
      ensure
        shaders.each { |s| GL.delete_shader(s) }
      end
    end

    # Makes it the current program.
    def use : Nil
      GL.use_program(@id)
    end

    # Returns the location of the uniform *name*, -1 when the program has
    # none.
    def uniform(name : String) : Int32
      @uniforms[name] ||= GL.get_uniform_location(@id, name.to_unsafe)
    end

    # Deletes the program.
    def delete : Nil
      GL.delete_program(@id)
      @uniforms.clear
    end

    protected def self.compile(kind : UInt32, source : String, stage : Symbol) : UInt32
      shader = GL.create_shader(kind)
      ptr = source.to_unsafe
      len = source.bytesize
      GL.shader_source(shader, 1, pointerof(ptr), pointerof(len))
      GL.compile_shader(shader)
      ok = 0
      GL.get_shaderiv(shader, COMPILE_STATUS, pointerof(ok))
      return shader unless ok == 0
      log = log(shader, program: false)
      GL.delete_shader(shader)
      raise Error.new("GL: #{stage} shader: #{log}")
    end

    protected def self.log(id : UInt32, program : Bool) : String
      len = 0
      program ? GL.get_programiv(id, INFO_LOG_LENGTH, pointerof(len)) : GL.get_shaderiv(id, INFO_LOG_LENGTH, pointerof(len))
      return "" if len <= 0
      buf = Bytes.new(len)
      program ? GL.get_program_info_log(id, len, pointerof(len), buf.to_unsafe) : GL.get_shader_info_log(id, len, pointerof(len), buf.to_unsafe)
      String.new(buf[0, len]).strip
    end
  end
end
