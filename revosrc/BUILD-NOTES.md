# The link settings for the revo login, and why

Three builds of the same tree, differing only in how the Release link treats
unreferenced code. Read from the run logs; the exe sizes are the linked
artefacts themselves.

| build | link settings | GameServer.exe | revo login in the image |
| --- | --- | --- | --- |
| stripped | `/OPT:REF` on (the project's own `OptimizeReferences`), no force | 572,928 bytes | no |
| **kept** | `/OPT:REF` on, plus `/INCLUDE:"??_7Revo@Login@State@Player@GameServer@@6B@"` | **579,072 bytes** | **yes** |
| blunt | `/OPT:REF` off (`OptimizeReferences` false) | 1,060,352 bytes | yes |

## Why the middle one

`Init::OnPacket` dispatches to the revo state through a pointer:
`case L::CQ_LoginRevo::s_nCode : return this->onRevoLogin(...)`, and
`onRevoLogin` calls `REVO()->OnPacket(...)`. That is a **virtual** call through
the singleton's stored pointer, and a virtual call makes no link-time reference
to the class's vtable or to its member functions - the vptr is followed at
runtime. `Singleton<Revo>::GetInstance()` only returns the stored pointer, so
nothing in the link names the vtable either.

The linker therefore saw no reference to `Revo::OnPacket`, `Revo::OnResponse`
and the rest, and `/OPT:REF` removed them as dead code. The map file showed
exactly that: only Revo's statics (the nonce map and its initialisers) survived
from `Revo.obj`, and no member function appeared. The exe then had no revo login
in it while still looking like a normal server build.

Forcing the vtable with `/INCLUDE` keeps the class and everything it points at,
which is what the runtime dispatch needs, and leaves `/OPT:REF` on so the linker
still strips everything else. That costs 6,144 bytes over the broken build.

Turning `/OPT:REF` off also works, but it is not a fix: it stops the linker
stripping anything, which is 487,424 extra bytes of unreferenced code. The
strings that appear only in that build are standard-library internals -
`messages_base`, `money_base`, `time_base`, `codecvt`, `collate`, `ctype`,
`_Mpunct`, and the `Singleton<Revo>` type name - and `.rsrc` and `.fptable` are
byte-identical across all three builds.

## How it is checked

`revobuild1.yml` builds with `/t:Rebuild` and then reads the exe byte by byte,
refusing to upload unless it contains `SA_ConsumeLaunchTicketByIp` and
`@i_window_seconds`. That check is what caught the stripped build in the first
place.

## Not established

Nothing here has been run. The exe contains the login; whether a client
completes the handshake against a real database has not been tested.
