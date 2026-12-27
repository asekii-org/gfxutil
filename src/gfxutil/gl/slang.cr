module GfxUtil::GL
  # Expands to the GLSL 4.30 core source of entry point *entry* of the Slang
  # module at *path*, a `String` for `Program.new`.
  #
  # *path* is relative to the calling file. *defines* are preprocessor
  # macros, `"NAME"` or `"NAME=VALUE"`. The entry point needs its
  # `[shader("vertex")]`, `[shader("fragment")]` or `[shader("compute")]`
  # attribute. Bindings come from `[[vk::binding(n)]]` (uniform blocks,
  # samplers, storage buffers) and `[[vk::location(n)]]` (vertex inputs).
  #
  # Compiling the caller needs the Slang compiler: the one named by the
  # `SLANGC` environment variable, else the one downloaded before, else
  # `slangc` on `PATH`. When there is none, the build downloads it from GitHub
  # (Linux with glibc). Results are cached
  # in `$XDG_CACHE_HOME/gfxutil/slang`; a module change or a different
  # compiler builds them again.
  #
  # ```
  # VERTEX   = GL.slang("shaders/text.slang", "vertex_main")
  # FRAGMENT = GL.slang("shaders/text.slang", "fragment_main", "COLOR=1")
  # program = GL::Program.new(vertex: VERTEX, fragment: FRAGMENT)
  # ```
  macro slang(path, entry, *defines, dir = __DIR__)
    {{ run("./slangc", dir, path, entry, defines.map(&.id).join(" ")) }}
  end
end
