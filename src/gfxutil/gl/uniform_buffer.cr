module GfxUtil::GL
  # A uniform buffer holding one *T* for the uniform block at binding point
  # *binding*. Needs the context current that made it.
  #
  # *T* must match the block's std140 layout: `Float32`, `Int32` and
  # `UInt32` fields, `StaticArray(Float32, 2)` or `StaticArray(Float32, 4)`
  # aligned to 8 or 16 bytes, and padding where std140 puts it.
  #
  # ```
  # @[Extern]
  # struct Params
  #   property color = StaticArray(Float32, 4).new(0_f32)
  # end
  #
  # params = GL::UniformBuffer(Params).new(0)
  # params.update(Params.new)
  # ```
  class UniformBuffer(T)
    # The GL buffer name.
    getter id : UInt32
    # The uniform block binding point.
    getter binding : UInt32

    # Makes the buffer for binding point *binding*.
    def initialize(binding : Int)
      @binding = binding.to_u32
      id = 0_u32
      GL.gen_buffers(1, pointerof(id))
      @id = id
      GL.bind_buffer(UNIFORM_BUFFER, @id)
      GL.buffer_data(UNIFORM_BUFFER, sizeof(T), nil, DYNAMIC_DRAW)
    end

    # Stores *value* and binds the buffer to its binding point.
    def update(value : T) : Nil
      GL.bind_buffer(UNIFORM_BUFFER, @id)
      GL.buffer_sub_data(UNIFORM_BUFFER, 0, sizeof(T), pointerof(value))
      bind
    end

    # Binds the buffer to its binding point.
    def bind : Nil
      GL.bind_buffer_base(UNIFORM_BUFFER, @binding, @id)
    end

    # Deletes the buffer.
    def delete : Nil
      GL.delete_buffers(1, pointerof(@id))
      @id = 0_u32
    end
  end
end
