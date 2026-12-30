-- debug.e : start-up tracing for diagnosing crashes.
--
-- Enable with  eui doom.ex -debug   (or set the environment variable EUDOOM_DEBUG=1).
-- Every message goes to the console AND is appended to eudoom_debug.log, with the file
-- closed after each line, so the log survives even a hard crash inside a DLL where
-- Euphoria cannot write ex.err. The last line in the log is the last step that completed.
include std/os.e
include std/io.e
include std/filesys.e

global integer dbg_on = 0
constant DBG_LOG = "eudoom_debug.log"

sequence cl = command_line()
for i = 1 to length(cl) do
    if equal(cl[i], "-debug") then dbg_on = 1 end if
end for
if sequence(getenv("EUDOOM_DEBUG")) then dbg_on = 1 end if

function join_args(sequence a)
    sequence s = ""
    for i = 1 to length(a) do s &= a[i] & " " end for
    return s
end function

global procedure dbg(sequence msg)
    if not dbg_on then return end if
    sequence line = sprintf("[%.3f] %s\n", {time(), msg})
    puts(2, line)
    flush(2)
    integer fh = open(DBG_LOG, "a")
    if fh != -1 then
        puts(fh, line)
        close(fh)
    end if
end procedure

if dbg_on then
    integer fh = open(DBG_LOG, "w")
    if fh != -1 then close(fh) end if
    sequence plat = "unknown"
    ifdef WINDOWS then
        plat = "Windows"
    elsifdef LINUX then
        plat = "Linux"
    elsifdef OSX then
        plat = "macOS"
    elsifdef UNIX then
        plat = "Unix"
    end ifdef
    sequence bits = "32-bit"
    ifdef BITS64 then
        bits = "64-bit"
    end ifdef
    dbg(sprintf("debug trace started: %s, %s Euphoria, cwd=%s", {plat, bits, current_dir()}))
    dbg("command line: " & join_args(cl))
end if
