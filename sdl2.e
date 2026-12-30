-- sdl2.e : minimal SDL2 binding through Euphoria's FFI (std/dll.e)
include std/dll.e
include std/machine.e
include std/filesys.e
include debug.e

atom sdl = 0
integer xInit, xCreateWindow, xCreateRenderer, xCreateTexture, xUpdateTexture, xRenderClear,
    xRenderCopy, xRenderPresent, xPollEvent, xGetKeyboardState, xGetTicks, xDelay,
    xSetRelativeMouseMode, xGetRelativeMouseState, xOpenAudioDevice, xPauseAudioDevice,
    xQueueAudio, xGetQueuedAudioSize, xQuit, xSetHint, xGetError, xShowCursor, xSetFullscreen, xLogicalSize
atom win = 0, ren = 0, tex = 0, pixmem = 0, evbuf = 0, kbstate = 0, mxp = 0, myp = 0, audbuf = 0
atom auddev = 0
xGetError = 0
global integer sdl_audio_ok = 0

global constant SC_A = 4, SC_D = 7, SC_E = 8, SC_S = 22, SC_W = 26, SC_1 = 30, SC_RETURN = 40,
    SC_ESCAPE = 41, SC_TAB = 43, SC_SPACE = 44, SC_RIGHT = 79, SC_LEFT = 80, SC_DOWN = 81, SC_UP = 82,
    SC_LCTRL = 224, SC_LSHIFT = 225, SC_LALT = 226, SC_RCTRL = 228, SC_RSHIFT = 229, SC_RALT = 230,
    SC_COMMA = 54, SC_PERIOD = 55, SC_F1 = 58, SC_F12 = 69, SC_PAUSE = 72, SC_MINUS = 45, SC_EQUALS = 46,
    SC_BACKSPACE = 42, SC_KPMINUS = 86, SC_KPPLUS = 87, SC_PAGEUP = 75, SC_PAGEDOWN = 78, SC_END = 77,
    SC_HOME = 74, SC_DELETE = 76

-- SDL2 uses the C (cdecl) calling convention. On 32-bit Windows, Euphoria's define_c_func assumes
-- stdcall unless the name starts with '+'; the wrong convention corrupts the stack and the
-- interpreter dies inside the DLL without writing ex.err.
ifdef WINDOWS then
    constant CCONV = "+"
elsedef
    constant CCONV = ""
end ifdef

function fn(sequence name, sequence args, atom ret)
    integer r = define_c_func(sdl, CCONV & name, args, ret)
    if r = -1 then
        puts(2, "SDL2 function missing: " & name & "\n")
        dbg("SDL2 function missing: " & name)
        abort(1)
    end if
    return r
end function

function pr(sequence name, sequence args)
    integer r = define_c_proc(sdl, CCONV & name, args)
    if r = -1 then
        puts(2, "SDL2 function missing: " & name & "\n")
        dbg("SDL2 function missing: " & name)
        abort(1)
    end if
    return r
end function

global function sdl_error()
    if xGetError = 0 then return "" end if
    atom p = c_func(xGetError, {})
    if p = 0 then return "" end if
    return peek_string(p)
end function

function err_if(integer failed)
    if failed then return "(SDL error: " & sdl_error() & ")" end if
    return "(ok)"
end function

function try_dll(sequence names)
    for i = 1 to length(names) do
        atom h = open_dll(names[i])
        if h != 0 then
            dbg("  open_dll(" & names[i] & ") -> loaded")
            return h
        end if
        dbg("  open_dll(" & names[i] & ") -> not found")
    end for
    return 0
end function

-- want_audio = 0 skips SDL's audio subsystem completely; soft = 1 asks for the software renderer
global function sdl_init(sequence title, integer w, integer h, integer want_audio, integer soft)
    dbg("SDL: loading library")
    sequence cl = command_line()
    sequence here = dirname(cl[2])
    if length(here) = 0 then here = "." end if
    sdl = try_dll({here & SLASH & "SDL2.dll", "SDL2.dll", "libSDL2-2.0.so.0", "libSDL2.so",
                   "libSDL2-2.0.0.dylib", "libSDL2.dylib", "/opt/homebrew/lib/libSDL2.dylib",
                   "/usr/local/lib/libSDL2.dylib"})
    if sdl = 0 then
        dbg("SDL: no SDL2 library could be loaded")
        return 0
    end if
    dbg(sprintf("SDL: library handle %d, binding functions (calling-convention prefix '%s')", {sdl, CCONV}))
    xGetError = fn("SDL_GetError", {}, C_POINTER)
    xInit = fn("SDL_Init", {C_UINT}, C_INT)
    xCreateWindow = fn("SDL_CreateWindow", {C_POINTER, C_INT, C_INT, C_INT, C_INT, C_UINT}, C_POINTER)
    xCreateRenderer = fn("SDL_CreateRenderer", {C_POINTER, C_INT, C_UINT}, C_POINTER)
    xCreateTexture = fn("SDL_CreateTexture", {C_POINTER, C_UINT, C_INT, C_INT, C_INT}, C_POINTER)
    xUpdateTexture = fn("SDL_UpdateTexture", {C_POINTER, C_POINTER, C_POINTER, C_INT}, C_INT)
    xRenderClear = fn("SDL_RenderClear", {C_POINTER}, C_INT)
    xRenderCopy = fn("SDL_RenderCopy", {C_POINTER, C_POINTER, C_POINTER, C_POINTER}, C_INT)
    xRenderPresent = pr("SDL_RenderPresent", {C_POINTER})
    xPollEvent = fn("SDL_PollEvent", {C_POINTER}, C_INT)
    xGetKeyboardState = fn("SDL_GetKeyboardState", {C_POINTER}, C_POINTER)
    xGetTicks = fn("SDL_GetTicks", {}, C_UINT)
    xDelay = pr("SDL_Delay", {C_UINT})
    xSetRelativeMouseMode = fn("SDL_SetRelativeMouseMode", {C_INT}, C_INT)
    xGetRelativeMouseState = fn("SDL_GetRelativeMouseState", {C_POINTER, C_POINTER}, C_UINT)
    xOpenAudioDevice = fn("SDL_OpenAudioDevice", {C_POINTER, C_INT, C_POINTER, C_POINTER, C_INT}, C_UINT)
    xPauseAudioDevice = pr("SDL_PauseAudioDevice", {C_UINT, C_INT})
    xQueueAudio = fn("SDL_QueueAudio", {C_UINT, C_POINTER, C_UINT}, C_INT)
    xGetQueuedAudioSize = fn("SDL_GetQueuedAudioSize", {C_UINT}, C_UINT)
    xQuit = pr("SDL_Quit", {})
    xSetHint = fn("SDL_SetHint", {C_POINTER, C_POINTER}, C_INT)
    xShowCursor = fn("SDL_ShowCursor", {C_INT}, C_INT)
    xSetFullscreen = fn("SDL_SetWindowFullscreen", {C_POINTER, C_UINT}, C_INT)
    xLogicalSize = fn("SDL_RenderSetLogicalSize", {C_POINTER, C_INT, C_INT}, C_INT)
    dbg("SDL: all functions bound; first native call follows (SDL_GetTicks)")
    dbg(sprintf("SDL: SDL_GetTicks() = %d", c_func(xGetTicks, {})))

    integer flags = #20
    if want_audio then flags += #10 end if
    dbg(sprintf("SDL: calling SDL_Init(#%x)", flags))
    integer r = c_func(xInit, {flags})
    dbg(sprintf("SDL: SDL_Init returned %d %s", {r, err_if(r < 0)}))
    if r < 0 and want_audio then
        dbg("SDL: retrying SDL_Init with video only")
        r = c_func(xInit, {#20})
        dbg(sprintf("SDL: SDL_Init(video) returned %d %s", {r, err_if(r < 0)}))
        want_audio = 0
    end if
    if r < 0 then return 0 end if
    c_func(xSetHint, {allocate_string("SDL_RENDER_SCALE_QUALITY"), allocate_string("0")})
    dbg("SDL: calling SDL_CreateWindow")
    win = c_func(xCreateWindow, {allocate_string(title), #2FFF0000, #2FFF0000, w, h, 4 + #20})
    dbg(sprintf("SDL: window = %d %s", {win, err_if(win = 0)}))
    if win = 0 then return 0 end if
    integer rflags = 0
    if soft then rflags = 1 end if
    dbg(sprintf("SDL: calling SDL_CreateRenderer(flags=%d)", rflags))
    ren = c_func(xCreateRenderer, {win, -1, rflags})
    dbg(sprintf("SDL: renderer = %d %s", {ren, err_if(ren = 0)}))
    if ren = 0 and not soft then
        dbg("SDL: retrying with the software renderer")
        ren = c_func(xCreateRenderer, {win, -1, 1})
        dbg(sprintf("SDL: renderer = %d %s", {ren, err_if(ren = 0)}))
    end if
    if ren = 0 then return 0 end if
    -- Doom's 320x200 was shown on 4:3 screens: keep that shape in any window, letterboxing as needed
    c_func(xLogicalSize, {ren, 320, 240})
    dbg("SDL: calling SDL_CreateTexture")
    tex = c_func(xCreateTexture, {ren, #16161804, 1, 320, 200})   -- RGB888, streaming
    dbg(sprintf("SDL: texture = %d %s", {tex, err_if(tex = 0)}))
    if tex = 0 then return 0 end if
    pixmem = allocate(320*200*4)
    evbuf = allocate(64)
    mxp = allocate(4)
    myp = allocate(4)
    dbg("SDL: calling SDL_GetKeyboardState")
    kbstate = c_func(xGetKeyboardState, {0})
    dbg(sprintf("SDL: keyboard state at %d", kbstate))

    if not want_audio then
        dbg("SDL: audio disabled")
        return 1
    end if
    -- audio: 22050 Hz, signed 16-bit, mono
    atom spec = allocate(32)
    mem_set(spec, 0, 32)
    poke4(spec, 22050)
    poke2(spec + 4, #8010)
    poke(spec + 6, 1)
    poke2(spec + 8, 1024)
    dbg("SDL: calling SDL_OpenAudioDevice")
    auddev = c_func(xOpenAudioDevice, {0, 0, spec, 0, 0})
    dbg(sprintf("SDL: audio device = %d %s", {auddev, err_if(auddev = 0)}))
    if auddev then
        c_proc(xPauseAudioDevice, {auddev, 0})
        audbuf = allocate(16384)
        sdl_audio_ok = 1
        dbg("SDL: audio started")
    end if
    return 1
end function

integer trace_present = 3, trace_poll = 3, trace_audio = 3

global procedure sdl_present(sequence fb, sequence pal)
    sequence px = repeat(0, 64000)
    for i = 1 to 64000 do px[i] = pal[fb[i]+1] end for
    poke4(pixmem, px)
    if trace_present then dbg("SDL: present: SDL_UpdateTexture") end if
    c_func(xUpdateTexture, {tex, 0, pixmem, 1280})
    if trace_present then dbg("SDL: present: SDL_RenderClear/Copy") end if
    c_func(xRenderClear, {ren})
    c_func(xRenderCopy, {ren, tex, 0, 0})
    if trace_present then dbg("SDL: present: SDL_RenderPresent") end if
    c_proc(xRenderPresent, {ren})
    if trace_present then
        dbg("SDL: present done")
        trace_present -= 1
    end if
end procedure

-- returns {quit, sequence of keydown scancodes}
global function sdl_poll()
    integer quit = 0
    sequence keys = {}
    if trace_poll then dbg("SDL: SDL_PollEvent") end if
    while c_func(xPollEvent, {evbuf}) do
        atom typ = peek4u(evbuf)
        if typ = #100 then
            quit = 1
        elsif typ = #300 then
            -- +10000 = auto-repeat, +100000 = Alt was held (keysym.mod, KMOD_ALT = #300)
            integer code = peek4u(evbuf + 16)
            if peek(evbuf + 13) then code += 10000 end if
            if and_bits(peek2u(evbuf + 24), #300) then code += 100000 end if
            keys &= code
        elsif typ = #401 then
            keys &= 1000 + peek(evbuf + 16)   -- mouse button down
        end if
    end while
    if trace_poll then
        dbg("SDL: events polled")
        trace_poll -= 1
    end if
    return {quit, keys}
end function

global function sdl_key(integer sc)
    return peek(kbstate + sc)
end function

global function sdl_mouse()
    atom b = c_func(xGetRelativeMouseState, {mxp, myp})
    return {peek4s(mxp), peek4s(myp), b}
end function

global integer sdl_fullscreen = 0

global procedure sdl_set_fullscreen(integer on)
    -- "fullscreen desktop": use the desktop resolution, no video mode switch
    integer flags = 0
    if on then flags = #1001 end if
    integer r = c_func(xSetFullscreen, {win, flags})
    dbg(sprintf("SDL: SDL_SetWindowFullscreen(%d) returned %d", {on, r}))
    if r = 0 then sdl_fullscreen = on end if
end procedure

global procedure sdl_grab(integer on)
    c_func(xSetRelativeMouseMode, {on})
end procedure

global function sdl_ticks()
    return c_func(xGetTicks, {})
end function

global procedure sdl_delay(integer ms)
    c_proc(xDelay, {ms})
end procedure

global function sdl_audio_queued()
    if not sdl_audio_ok then return 1000000 end if
    return c_func(xGetQueuedAudioSize, {auddev})
end function

global procedure sdl_audio_queue(sequence samples)
    if not sdl_audio_ok then return end if
    poke2(audbuf, and_bits(samples, #FFFF))
    if trace_audio then dbg(sprintf("SDL: SDL_QueueAudio(%d bytes)", length(samples)*2)) end if
    c_func(xQueueAudio, {auddev, audbuf, length(samples)*2})
    if trace_audio then
        dbg("SDL: audio queued")
        trace_audio -= 1
    end if
end procedure

global procedure sdl_quit()
    c_proc(xQuit, {})
end procedure
