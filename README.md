# ZX81TERM

ZX81TERM is a Z80 assembly terminal for a Sinclair ZX81 connected to a Wi-Fi modem running RS-232 ZiModem firmware. At startup you can choose **1200, 2400, 4800, or 9600 baud**, all at **8N1**. The terminal opens in **40 columns** and also supports **64 and 80 columns**. All three modes have 24 scrollable text rows and two fixed status lines, for 26 rows total. The 80-column mode packs three-pixel glyphs side by side for denser text.

<img src="splash-preview.png" alt="ZX81TERM intro screen showing Earth connected to a Wi-Fi modem" width="100%">

## Load and connect

1. Copy `ZX81TERM.P` to the ZXpand SD card.
2. Enable the ZXpand high memory mapping if it is currently off. On a classic ZXpand the command is `LLIST "M=H"`. The high-resolution display needs WRX-compatible RAM from `$8000` through `$B3FF`. The serial interface needs ZXpand firmware with the firmware-M serial commands used by the official serial example.
3. On the ZX81, enter `LOAD "ZX81TERM"`. It should start automatically. If BASIC is still at its prompt after loading, enter `RUN 10`. The startup artwork appears for five seconds. Press any key to open the baud menu sooner. [Startup artwork](splash.png)
4. At the speed menu, press **1** for 1200, **2** for 2400, **3** for 4800, or **4** for 9600 baud. **Enter** starts at 1200 or keeps the current speed if you reopened the menu. Match the modem’s current serial speed.
5. With the modem in command mode and set to the selected speed, 8 data bits, no parity, and 1 stop bit, type `AT` and press **ENTER**. The modem should reply `OK`. The program uses TX, RX and ground without hardware flow control. Match the baud and flow control settings on your modified ZiModem firmware. On breakout variants with a TTL-only connector, use an RS-232 level adapter.
6. For a Telnet BBS, replace the name and port in `ATDT"bbs.example.org:23"` and press **ENTER**. Use **SHIFT+P** for the quotes and **SHIFT+Z** for the colon. To get back to ZiModem command mode during a stream, pause, type `+++`, then pause again. Use **SHIFT+K** for the plus sign.

The block cursor shows where text will appear in every width. Local echo starts off. Enable it if the modem or remote system leaves your typing invisible. Shift+0 sends ASCII backspace. The terminal erases the previous character when ZiModem echoes the backspace in command mode or when local echo is enabled. Incoming text keeps its original case. The terminal handles CR, LF, backspace and tabs.

ZX81TERM confirms key presses and releases across two video frames to prevent contact bounce from sending extra characters. It reads a batch of serial bytes before drawing them. At 9600 baud it uses smaller batches so it can check the receive queue more often.

Hold **Shift+Enter** for about half a second to reopen the baud menu. The terminal restores the displayed text when you leave the menu. Change speeds with the modem in command mode and no transfer in progress.

## ANSI BBS support

Choose **ANSI** on a BBS that offers it. ZX81TERM handles cursor movement, positioning, saving, restoring, and reporting. It supports character, line, and screen erases, cursor visibility, automatic wrap control, and application cursor keys. The BBS can draw in the 24 text rows in any column mode. For screens laid out for 80 columns, tap **Shift+Enter** to select 80 columns before dialing.

The monochrome display maps ANSI black backgrounds to the current screen's normal background. White and bright backgrounds use the opposite contrast, and ANSI reverse video toggles that contrast. DEC line drawing and CP437 boxes, shades, and blocks use bitmap glyphs sized for each column mode. Single and double borders use the same one-pixel strokes. Foreground colors, scrolling regions, and alternate screens are ignored.

Hold **Shift+5**, **Shift+6**, **Shift+7**, or **Shift+8** to send Left, Down, Up, or Right. Tap these keys to type their usual punctuation.

## SD card file transfers

1. Connect to the BBS using an 8-bit transparent modem connection. Disable PETSCII translation and serial XON/XOFF for binary file transfers. In particular, choose a ZiModem dial option without the `X` flag. If the connection uses Telnet, both ends need to pass binary data.
2. Select the file and protocol at the remote end. Hold **Shift+D** in ZX81TERM, then press **1** to receive with XMODEM, **2** to send with XMODEM, **3** to receive with ZMODEM, or **4** to send with ZMODEM.
3. Enter a filename in the current ZXpand SD directory, such as `FILE.BIN`. Use a DOS 8.3 name with letters, digits or hyphens and an explicit extension. For a download, this is the name to save on the card. For an upload, this is the file to read. Press **Enter** to start, or **Shift+Space** to cancel.

Downloads use `ZX81TERM.TMP` in the current directory and rename it after the transfer and size check succeed. A download refuses to overwrite an existing destination or temporary file. Cancelling removes the temporary file when the card responds. Transfers need ZXpand file and serial commands and high RAM through `$B7FF`.

XMODEM supports checksum and CRC-16. It receives 128-byte and 1 KiB blocks and sends 128-byte blocks. XMODEM carries no exact file length, so downloads retain any padding the sender added. ZMODEM uses CRC-16 and transfers one file per session with an exact byte count.

## Running above 1200 baud

At 2400, 4800 and 9600 baud, ZX81TERM sends XOFF as the ZXpand receive queue fills and XON once it drains. This lets the modem send at the selected baud while the ZX81 draws at its own pace. The modem must honor software flow control in both command mode and the selected BBS connection.

At those rates, ZX81TERM drains the ZXpand into a 1 KiB software queue, including during redraws and while the help or baud menu is open. If the modem ignores XOFF and the queue fills, ZX81TERM discards excess bytes and shows `RX LOST` in the top bar. The notice stays visible until you restart or change baud. This keeps excess bytes from piling up in the ZXpand hardware buffer when the software can still read it.

1. While the terminal and modem are talking at the current speed, enter `ATF1` to enable XON/XOFF in ZiModem command mode.
2. Enter `ATB9600` for 9600 baud, or substitute 2400 or 4800. The modem switches immediately.
3. Hold **Shift+Enter**, choose the matching terminal speed, then send `AT` and check for `OK`.
4. For a Telnet connection, use `ATDTX"bbs.example.org:23"`. The `X` enables XON/XOFF for that stream. For a stored phonebook entry, enable its XON/XOFF option.

The baud menu sets the ZXpand side of the link. Text can appear at similar speeds even when the serial rates differ, because the ZX81 still has to draw each character between video frames. If plain `AT` produces garbage at a newly selected rate, check that the modem also switched before dialing.

At the higher rates, ZX81TERM checks the controller's ID if several receive batches report the same count and leading byte. If the controller fails the check twice, ZX81TERM stops with `ZXPAND RX STALLED`. Repeated text displays normally when the controller passes the check. If the expansion stays unresponsive after the error, power-cycle it before reconnecting.

## Status lines and help

The inverse top line shows the ZX81TERM version at the left and the selected baud rate at the far right. The inverse bottom line shows the column mode, connection state and elapsed time, and `S9-HELP` at the right. Hold **Shift+9** to open the shortcut guide and press **Enter** to return to the same screen. A quick tap of **Shift+9** clears the terminal text.

Connection state tracks the modem's verbose `CONNECT`, `NO CARRIER`, and `READY.` responses. It reports the dial-up session, independently of the modem's Wi-Fi association. The timer starts at `CONNECT` and holds the last elapsed time when the session ends. ZX81TERM recognizes `NO CARRIER` even if it follows remote text on the same line. If your modem uses numeric responses, send `ATV1` in command mode to enable the words ZX81TERM recognizes.

## Sound

The startup screen plays a four-note melody on the ZXpand AY sound output. An incoming ASCII BEL (byte 7) plays a short tone in every column mode. You can use the keyboard and receive serial text during the bell. Leaving ZX81TERM silences its sound channel.

Each keystroke sent to the modem makes a short, decaying AY tone with a Spectrum-like pitch. The decay takes about 10 ms at a 1.625 MHz AY clock. The startup melody and modem bell take priority over the click.

## ZX81 keys

Hold **Shift+A** to invert the active picture, including the status lines and menus. Hold it again to return to normal video. The stock ZX81's outer video border is outside the controllable picture, so it remains white.

| Key | Action |
| --- | --- |
| **SHIFT+ENTER**, tap | Cycle through 40, 64, and 80 columns and clear the screen |
| **SHIFT+ENTER**, hold | Reopen the baud-rate selection menu |
| **SHIFT+A**, tap | Toggle keyboard input between uppercase and lowercase |
| **SHIFT+A**, hold | Toggle normal and inverse video |
| **SHIFT+1** | Send `!` |
| **SHIFT+3** | Send `&` |
| **SHIFT+E** | Toggle local echo |
| **SHIFT+9**, tap | Clear the scrolling text |
| **SHIFT+9**, hold | Open the shortcut and punctuation guide |
| **SHIFT+SPACE** | Return to BASIC |
| **ENTER** | Send carriage return |
| **SHIFT+0** | Send ASCII backspace and erase the previous displayed character on echo |
| **SHIFT+W** | Send ASCII tab |
| **SHIFT+Q** | Send ASCII Escape |
| **SHIFT+5/6/7/8**, hold | Send ANSI Left/Down/Up/Right |
| **SHIFT+D**, hold | Open the SD card file transfer menu |

Shifted ASCII punctuation follows the ZX81 key legends wherever the stock keyboard has a matching printable ASCII character. The remaining symbols use the spare shifted keys. The printed pound sign is outside ASCII, so **SHIFT+SPACE** remains the exit shortcut.

| Keys in order | Characters in the same order |
| --- | --- |
| Z X C V | `:` `;` `?` `/` |
| P O I U | `"` `)` `(` `$` |
| L K J | `=` `+` `-` |
| Period M N B | `,` `>` `<` `*` |
| S D F G | `#` `[` `%` `_` |
| R T | Closing square bracket, backslash |
| 1 2 3 4 5 | `!` `@` `&` apostrophe, grave accent |
| 8 7 6 | Vertical bar, `{` `}` |
| Y H | `~` `^` |

## Build

Use the ABASM Z80 assembler. Run this from the source directory. The splash uses `splash.zx0`, a ZX0-compressed copy of the 256×192 `splash.png` stored in 32 byte columns from top to bottom. [ZX0 license](ZX0-LICENSE.txt)

```sh
python3 /path/to/abasm.py zx81term.asm -o ZX81TERM.P
```

The assembly emits the ZX81 system variables, BASIC launcher and terminal in a single `.P` file. The startup menu sets the ZXpand port speed. The modem retains its own speed setting.

The assembled program was exercised in a Z80 CPU emulator with simulated keyboard, ZXpand SD and serial, and AY I/O. The splash bitmap was verified pixel for pixel, with timing and menu transitions tested at 50 and 60 Hz. Both transfer protocols were tested in both directions against lrzsz, including ZMODEM transfers beyond 64 KiB. Further tests covered XMODEM CRC recovery, cancellation, short SD writes, and existing-file protection. Physical hardware verification is pending.

- [ZXpand user manual](https://github.com/charlierobson/ZXpand-Vitamins/wiki/ZXpand---Online-Manual)
- [ZXpand serial programming example](https://github.com/charlierobson/ZXpand-Vitamins/blob/master/serial-breakout/serialio.c)
- [Independent ZXpand+ serial buffer measurements](https://github.com/matias-enroth/zedwire/blob/main/docs/zxpand-serial.md)
- [ZiModem 3.4 command and flow control reference](https://github.com/bozimmerman/Zimodem/blob/f3570442f79d0d7ee1edb8f3c11ea9657579a7da/README)
- [ZXpand AY register programming example](https://github.com/charlierobson/ZXpand-Vitamins/blob/master/sfxplay-mc/ayfxplay.asm)
- [WRX raster timing reference by Kelly Abrantes Murta](https://github.com/charlierobson/ZXpand-Vitamins/blob/master/zxpand-commander/tviewer.asm)
- [ZiModem documentation](https://github.com/bozimmerman/Zimodem)
- [ABASM cross-assembler](https://github.com/fragarco/abasm)
- [Font licenses](FONT-LICENSES.txt)

## License

ZX81TERM is released under the [MIT License](LICENSE). Parts by others keep their own licenses: the ZX0 decoder ([BSD 3-Clause](ZX0-LICENSE.txt)) and the fonts ([BSD licenses](FONT-LICENSES.txt)).

The WRX display routine in `zx81term.asm` (`raster` and the `scanline` routines) is also not covered by the MIT License. It closely follows [`tviewer.asm`](https://github.com/charlierobson/ZXpand-Vitamins/blob/master/zxpand-commander/tviewer.asm) by Kelly Abrantes Murta, for which no license was found.
