module GfxUtil
  # :nodoc:
  # libEGL: where the renderers find the OpenGL functions of the context
  # that is current, what an embedded terminal needs for a context of its
  # own without a surface and a dma-buf of what it draws, and the window
  # surfaces of a Wayland client.
  @[::Link("EGL")]
  lib LibEGL
    alias Display = Void*
    alias Config = Void*
    alias Context = Void*
    alias Surface = Void*
    alias Image = Void*

    PLATFORM_SURFACELESS_MESA                = 0x31DD_u32
    PLATFORM_WAYLAND_KHR                     = 0x31D8_u32
    NONE                                     =     0x3038
    ALPHA_SIZE                               =     0x3021
    BLUE_SIZE                                =     0x3022
    GREEN_SIZE                               =     0x3023
    RED_SIZE                                 =     0x3024
    DEPTH_SIZE                               =     0x3025
    STENCIL_SIZE                             =     0x3026
    SAMPLES                                  =     0x3031
    SAMPLE_BUFFERS                           =     0x3032
    SURFACE_TYPE                             =     0x3033
    WINDOW_BIT                               =     0x0004
    RENDERABLE_TYPE                          =     0x3040
    OPENGL_BIT                               =     0x0008
    OPENGL_ES2_BIT                           =     0x0004
    OPENGL_ES3_BIT                           =     0x0040
    OPENGL_API                               = 0x30A2_u32
    OPENGL_ES_API                            = 0x30A0_u32
    EXTENSIONS                               =     0x3055
    DRAW                                     =     0x3059
    READ                                     =     0x305A
    CONTEXT_MAJOR_VERSION                    =     0x3098
    CONTEXT_MINOR_VERSION                    =     0x30FB
    CONTEXT_OPENGL_PROFILE_MASK              =     0x30FD
    CONTEXT_OPENGL_CORE_PROFILE_BIT          =          1
    CONTEXT_OPENGL_COMPATIBILITY_PROFILE_BIT =          2
    CONTEXT_OPENGL_DEBUG                     =     0x31B0
    GL_TEXTURE_2D_KHR                        = 0x30B1_u32
    GL_TEXTURE_LEVEL_KHR                     =     0x30BC
    IMAGE_PRESERVED_KHR                      =     0x30D2
    TRUE                                     =          1
    WIDTH                                    =     0x3057
    HEIGHT                                   =     0x3056
    LINUX_DMA_BUF_EXT                        = 0x3270_u32
    LINUX_DRM_FOURCC_EXT                     =     0x3271
    # fd, offset, pitch of planes 0-2, then of plane 3.
    DMA_BUF_PLANES = { {0x3272, 0x3273, 0x3274}, {0x3275, 0x3276, 0x3277}, {0x3278, 0x3279, 0x327A},
                      {0x3440, 0x3441, 0x3442} }
    # Modifier low and high halves of planes 0-3.
    DMA_BUF_MODIFIERS = { {0x3443, 0x3444}, {0x3445, 0x3446}, {0x3447, 0x3448}, {0x3449, 0x344A} }

    # Extensions: looked up with `eglGetProcAddress`.
    alias CreateImage = Proc(Display, Context, UInt32, Void*, Int32*, Image)
    alias DestroyImage = Proc(Display, Image, UInt32)
    alias ExportQuery = Proc(Display, Image, Int32*, Int32*, UInt64*, UInt32)
    alias Export = Proc(Display, Image, Int32*, Int32*, Int32*, UInt32)

    fun eglGetPlatformDisplay(platform : UInt32, native : Void*, attribs : LibC::SSizeT*) : Display
    fun eglInitialize(display : Display, major : Int32*, minor : Int32*) : UInt32
    fun eglTerminate(display : Display) : UInt32
    fun eglBindAPI(api : UInt32) : UInt32
    fun eglChooseConfig(display : Display, attribs : Int32*, configs : Config*, size : Int32, count : Int32*) : UInt32
    fun eglCreateContext(display : Display, config : Config, share : Context, attribs : Int32*) : Context
    fun eglDestroyContext(display : Display, context : Context) : UInt32
    fun eglMakeCurrent(display : Display, draw : Surface, read : Surface, context : Context) : UInt32
    fun eglCreatePlatformWindowSurface(display : Display, config : Config, window : Void*, attribs : LibC::SSizeT*) : Surface
    fun eglDestroySurface(display : Display, surface : Surface) : UInt32
    fun eglSwapBuffers(display : Display, surface : Surface) : UInt32
    fun eglSwapInterval(display : Display, interval : Int32) : UInt32
    fun eglCreateImage(display : Display, context : Context, target : UInt32, buffer : Void*, attribs : LibC::SSizeT*) : Image
    fun eglDestroyImage(display : Display, image : Image) : UInt32
    fun eglGetError : Int32
    fun eglGetCurrentDisplay : Display
    fun eglGetCurrentContext : Context
    fun eglGetCurrentSurface(which : Int32) : Surface
    fun eglQueryString(display : Display, name : Int32) : UInt8*
    fun eglGetProcAddress(name : UInt8*) : Void*
  end
end
