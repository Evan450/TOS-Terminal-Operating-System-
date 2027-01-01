import java.io.BufferedReader;
import java.io.FileDescriptor;
import java.io.FileOutputStream;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.nio.file.StandardCopyOption;
import java.util.ArrayDeque;
import java.util.Arrays;
import java.util.Base64;
import java.util.Deque;
import java.util.concurrent.BlockingQueue;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.TimeUnit;

import javax.sound.sampled.AudioFormat;
import javax.sound.sampled.AudioSystem;
import javax.sound.sampled.SourceDataLine;

import scala.Option;

import totoro.ocelot.brain.Ocelot;
import totoro.ocelot.brain.entity.FloppyManaged;
import totoro.ocelot.brain.entity.Screen;
import totoro.ocelot.brain.entity.machine.Machine;
import totoro.ocelot.brain.event.BeepEvent;
import totoro.ocelot.brain.event.BeepPatternEvent;
import totoro.ocelot.brain.event.Event;
import totoro.ocelot.brain.event.EventBus;
import totoro.ocelot.brain.util.FontUtils;
import totoro.ocelot.brain.util.GenericTextBuffer;
import totoro.ocelot.brain.util.PackedColor;

/**
 * TOS in a terminal: HeadlessTOS's machine, drawn on stdout and typed at
 * through stdin. Driven by term-emulator.py, which owns the console (raw
 * keys, mouse, the Ctrl+] menu) and sends what happened as lines of text.
 * Nothing but the picture goes to stdout; everything a library prints goes to
 * stderr, which the driver points at a log file.
 *
 * Takes HeadlessTOS's machine options (--boot, --bios, --work, --profile, ...)
 * and its own:
 *   --term WxH          the terminal's size in cells
 *   --size WxH          a screen of exactly this size, instead of one that
 *                       follows the terminal
 *   --eeprom-data FILE  the EEPROM's data field, kept between runs
 *   --mute              no beeps
 *
 * stdin, one command a line; X and Y are terminal cells from 0:
 *   d CODE CHAR, u CODE CHAR     a key goes down or up (LWJGL code, character)
 *   paste BASE64                 a clipboard paste, UTF-8
 *   down|drag|up X Y BUTTON, scroll X Y DIRECTION
 *   size W H                     the terminal was resized
 *   bar [TEXT]                   show TEXT over the bottom row; none: stop
 *   power, reset                 the power button; off and on again
 *   view N                       show and type at screen N (--seats 2)
 *   eject, insert NAME           the disk drive
 *   shot FILE                    write the screen's text to FILE
 *   quit                         also what the end of stdin means
 *
 * Exit: 0 TOS shut itself down, 10 quit, 3 the machine would not start,
 * 70 a bug here (the log has the trace).
 */
public class TerminalTOS {
  /** TOS's "auto" resolution is a screen's size in blocks times this many
   *  columns and rows (RES_DEFAULTS in kernel/screen.lua). The screen is
   *  given the size in blocks that makes it come out as the terminal's. */
  static final double COLS_PER_BLOCK = 10, ROWS_PER_BLOCK = 4;
  static final int BLANK = 0x000000, TEXT = 0xc0c0c0;
  static final long TICK = 50_000_000L;   // 20 a second, as the game keeps

  static OutputStream out;
  static int termW, termH, capW, capH;
  static boolean fixedSize;
  static int view = 0;                    // index into HeadlessTOS.screens
  static String menuBar = "", notice = "";
  static boolean dirty = true;

  static Screen shown() { return HeadlessTOS.screens.get(view); }

  // ── The screen's size ─────────────────────────────────────────────

  /** Make every screen as large as the terminal allows, up to its tier. */
  static void fit() {
    int w = Math.min(termW, capW), h = Math.min(termH, capH);
    for (Screen s : HeadlessTOS.screens) {
      boolean filled = s.getWidth() == fitW && s.getHeight() == fitH;
      s.setAspectRatio(w / COLS_PER_BLOCK, h / ROWS_PER_BLOCK);
      s.setMaximumResolution(w, h);
      // A screen that filled the old terminal fills the new one. One that
      // somebody set smaller (`screen res 80x25`) is only cut to fit.
      int nw = filled ? w : Math.min(s.getWidth(), w), nh = filled ? h : Math.min(s.getHeight(), h);
      if (nw != s.getWidth() || nh != s.getHeight()) s.setResolution(nw, nh);
    }
    fitW = w;
    fitH = h;
  }
  static int fitW, fitH;

  // ── Drawing ───────────────────────────────────────────────────────
  // `front` is what the terminal shows, cell by cell; a frame sends only the
  // cells that differ from it.
  static int[] frontCh, frontFg, frontBg;
  static int offX, offY;                  // the screen's corner, for the mouse
  // The screen as it was at the last frame, to see cheaply that it changed.
  static int[][] seenCh;
  static short[][] seenCol;
  static final int[] seenPalette = new int[16];
  static int seenDepth = -1;

  static void forgetFront() {
    frontCh = new int[termW * termH];
    frontFg = new int[termW * termH];
    frontBg = new int[termW * termH];
    Arrays.fill(frontCh, -1);
    dirty = true;
  }

  static boolean changed(Screen s, int[][] ch, short[][] col) {
    int depth = s.getColorDepth().id();   // 0 is one bit, which has no palette
    boolean c = depth != seenDepth;
    seenDepth = depth;
    for (int i = 0; i < 16 && depth > 0; i++) {
      int p = s.getPaletteColor(i);
      if (p != seenPalette[i]) { seenPalette[i] = p; c = true; }
    }
    if (seenCh == null || seenCh.length != ch.length || seenCol.length != col.length) {
      seenCh = new int[ch.length][];
      seenCol = new short[col.length][];
      c = true;
    }
    for (int y = 0; y < ch.length && y < col.length; y++) {
      if (!Arrays.equals(seenCh[y], ch[y])) { seenCh[y] = ch[y].clone(); c = true; }
      if (!Arrays.equals(seenCol[y], col[y])) { seenCol[y] = col[y].clone(); c = true; }
    }
    return c;
  }

  /**
   * What a cell may send to the terminal. The screen can hold any character,
   * and one below space or in 0x80-0x9f is an instruction to a terminal, not
   * a picture: a file shown inside TOS could otherwise drive the terminal
   * outside it. Nothing that takes no width of its own may pass either, or
   * the row after it would sit one cell to the left.
   */
  static int printable(int c) {
    if (c < 0x20 || (c >= 0x7f && c < 0xa0)) return ' ';
    if (c < 0x300) return c == 0xad ? '-' : c;
    if (c > 0x10ffff || (c >= 0xd800 && c <= 0xdfff)) return 0xfffd;
    return FontUtils.wcwidth(c) < 1 ? 0xfffd : c;
  }

  /** The bar's text on a row of its own, or null when there is none. */
  static String bar() {
    String b = menuBar.isEmpty() ? notice : menuBar;
    return b.isEmpty() ? null : b;
  }

  static void render() throws Exception {
    Screen s = shown();
    GenericTextBuffer data = s.data();
    int[][] ch = data.buffer();
    short[][] col = data.color();
    if (changed(s, ch, col)) dirty = true;
    if (!dirty) return;
    dirty = false;

    int w = s.getPowerState() ? s.getViewportWidth() : 0, h = Math.min(s.getViewportHeight(), seenCh.length);
    offX = Math.max(0, (termW - w) / 2);
    offY = Math.max(0, (termH - h) / 2);
    String bar = bar();
    StringBuilder sb = new StringBuilder("\u001b[?2026h");   // one picture, not a wipe
    int atX = -1, atY = -1, fg = -1, bg = -1;
    for (int ty = 0; ty < termH; ty++) {
      boolean isBar = bar != null && ty == termH - 1;
      int y = ty - offY;
      int[] rowCh = !isBar && y >= 0 && y < h ? seenCh[y] : null;
      short[] rowCol = rowCh != null && y < seenCol.length ? seenCol[y] : null;
      for (int tx = 0; tx < termW; tx++) {
        int c = ' ', f = TEXT, b = BLANK, width = 1;
        int x = tx - offX;
        if (isBar) {
          c = tx >= 1 && tx <= bar.length() ? printable(bar.charAt(tx - 1)) : ' ';
          f = 0x000000;
          b = 0xffb000;
        } else if (rowCol != null && x >= 0 && x < w && x < rowCh.length && x < rowCol.length) {
          c = printable(rowCh[x]);
          f = PackedColor.unpackForeground(rowCol[x], data.format()) & 0xffffff;
          b = PackedColor.unpackBackground(rowCol[x], data.format()) & 0xffffff;
          // A wide character owns the next cell too, if that cell is there.
          if (c >= 0x1100 && FontUtils.wcwidth(c) > 1) {
            if (tx + 1 < termW && x + 1 < w) width = 2;
            else c = ' ';
          }
        }
        if (c == ' ') f = fg < 0 ? f : fg;   // nothing of a space is the foreground
        int i = ty * termW + tx;
        boolean same = frontCh[i] == c && frontBg[i] == b && (c == ' ' || frontFg[i] == f);
        if (!same) {
          if (atX != tx || atY != ty) sb.append("\u001b[").append(ty + 1).append(';').append(tx + 1).append('H');
          if (f != fg) { rgb(sb, 38, f); fg = f; }
          if (b != bg) { rgb(sb, 48, b); bg = b; }
          sb.appendCodePoint(c);
          // Terminals agree on the width of these and argue about the rest,
          // so after anything else the cursor is placed, never assumed.
          boolean sure = c < 0x7f || (c >= 0x2500 && c <= 0x259f);
          atX = sure ? tx + 1 : -1;
          atY = ty;
          frontCh[i] = c;
          frontFg[i] = f;
          frontBg[i] = b;
        }
        if (width == 2) {
          // Covered by the character: unknown to the front, so whatever
          // comes here next is drawn.
          tx++;
          frontCh[i + 1] = same ? frontCh[i + 1] : -2;
        }
      }
    }
    sb.append("\u001b[?2026l");
    if (atY < 0) return;
    out.write(sb.toString().getBytes(StandardCharsets.UTF_8));
    out.flush();
  }

  static void rgb(StringBuilder sb, int which, int c) {
    sb.append("\u001b[").append(which).append(";2;").append(c >> 16 & 255).append(';')
        .append(c >> 8 & 255).append(';').append(c & 255).append('m');
  }

  // ── Beeps ─────────────────────────────────────────────────────────

  /** The square wave a computer makes, quietly, one after another. */
  static class Beeper extends scala.runtime.AbstractPartialFunction<Event, scala.runtime.BoxedUnit> {
    private final BlockingQueue<int[]> queue = new LinkedBlockingQueue<>(32);

    Beeper() {
      Thread t = new Thread(() -> {
        try {
          AudioFormat format = new AudioFormat(44100f, 8, 1, true, false);
          for (;;) {
            int[] tone = queue.take();
            try (SourceDataLine line = AudioSystem.getSourceDataLine(format)) {
              line.open(format);
              line.start();
              for (; tone != null; tone = queue.poll(200, TimeUnit.MILLISECONDS)) {
                byte[] wave = new byte[44100 * Math.min(tone[1], 5000) / 1000];
                if (tone[0] > 0)
                  for (int i = 0; i < wave.length; i++)
                    wave[i] = (byte) ((long) i * 2 * tone[0] / 44100 % 2 == 0 ? 10 : -10);
                line.write(wave, 0, wave.length);
              }
              line.drain();
            }
          }
        } catch (Exception | LinkageError e) {
          System.err.println("[terminal] no sound: " + e);   // no sound card, say
        }
      }, "beeper");
      t.setDaemon(true);
      t.start();
    }

    @Override public boolean isDefinedAt(Event e) {
      return e instanceof BeepEvent || e instanceof BeepPatternEvent;
    }

    @Override @SuppressWarnings("unchecked")
    public <A1 extends Event, B1> B1 applyOrElse(A1 e, scala.Function1<A1, B1> dflt) {
      if (!isDefinedAt(e)) return dflt.apply(e);
      if (e instanceof BeepEvent) {
        queue.offer(new int[] { ((BeepEvent) e).frequency(), ((BeepEvent) e).duration() });
      } else {
        for (char c : ((BeepPatternEvent) e).pattern().toCharArray()) {
          queue.offer(new int[] { 1000, c == '-' ? 400 : 200 });
          queue.offer(new int[] { 0, 50 });
        }
      }
      return (B1) scala.runtime.BoxedUnit.UNIT;
    }
  }

  // ── The EEPROM, kept between runs ─────────────────────────────────
  static Path codeFile, dataFile;
  static byte[] savedCode, savedData;

  static void keepEeprom() throws Exception {
    byte[] data = HeadlessTOS.mainEeprom.volatileData();
    if (dataFile != null && !Arrays.equals(data, savedData)) { replace(dataFile, data); savedData = data; }
    Option<byte[]> code = HeadlessTOS.mainEeprom.codeBytes();
    if (code.isDefined() && !Arrays.equals(code.get(), savedCode)) {
      replace(codeFile, code.get());
      savedCode = code.get();
    }
  }

  static void replace(Path file, byte[] bytes) throws Exception {
    Path tmp = file.resolveSibling(file.getFileName() + ".tmp");
    Files.write(tmp, bytes);
    Files.move(tmp, file, StandardCopyOption.REPLACE_EXISTING);
  }

  // ── Commands ──────────────────────────────────────────────────────
  static final BlockingQueue<String> commands = new LinkedBlockingQueue<>();
  static final Deque<String> pasting = new ArrayDeque<>();
  static boolean quit, switchedOff;

  static void obey(String line) throws Exception {
    String[] a = line.split(" ");
    Machine m = HeadlessTOS.machine;
    switch (a[0]) {
      case "d": shown().keyDown((char) Integer.parseInt(a[2]), Integer.parseInt(a[1]), HeadlessTOS.USER); break;
      case "u": shown().keyUp((char) Integer.parseInt(a[2]), Integer.parseInt(a[1]), HeadlessTOS.USER); break;
      case "paste": {
        // OpenComputers sends a paste as one signal a line, and a machine
        // holds 256 signals: they go in a few at a time (see `loop`).
        String text = new String(Base64.getDecoder().decode(a[1]), StandardCharsets.UTF_8);
        for (int from = 0; from < text.length(); ) {
          int nl = text.indexOf('\n', from), to = nl < 0 ? text.length() : nl + 1;
          pasting.add(text.substring(from, to));
          from = to;
        }
        break;
      }
      case "down": case "drag": case "up": case "scroll": {
        int x = Integer.parseInt(a[1]) - offX, y = Integer.parseInt(a[2]) - offY, n = Integer.parseInt(a[3]);
        Screen s = shown();
        if (x < 0 || y < 0 || x >= s.getViewportWidth() || y >= s.getViewportHeight()) break;
        if (a[0].equals("down")) s.mouseDown(x, y, n, HeadlessTOS.USER);
        else if (a[0].equals("drag")) s.mouseDrag(x, y, n, HeadlessTOS.USER);
        else if (a[0].equals("up")) s.mouseUp(x, y, n, HeadlessTOS.USER);
        else s.mouseScroll(x, y, n, HeadlessTOS.USER);
        break;
      }
      case "size":
        termW = Integer.parseInt(a[1]);
        termH = Integer.parseInt(a[2]);
        if (!fixedSize) fit();
        forgetFront();
        break;
      case "bar": menuBar = line.length() > 4 ? line.substring(4) : ""; dirty = true; break;
      case "power": if (m.isRunning()) { switchedOff = true; m.stop(); } else start(m); break;
      case "reset": if (m.isRunning()) { restart = true; m.stop(); } else start(m); break;
      case "view": {
        int n = Integer.parseInt(a[1]) - 1;
        if (n >= 0 && n < HeadlessTOS.screens.size()) view = n;
        dirty = true;
        break;
      }
      case "eject": if (HeadlessTOS.floppyDrive != null) HeadlessTOS.floppyDrive.inventory().apply(0).remove(); break;
      case "insert": {
        FloppyManaged f = HeadlessTOS.floppies.get(a[1]);
        if (f == null) break;
        if (HeadlessTOS.floppyDrive.inventory().apply(0).nonEmpty())
          HeadlessTOS.floppyDrive.inventory().apply(0).remove();
        HeadlessTOS.floppyDrive.inventory().apply(0).put(f);
        break;
      }
      case "shot": replace(Paths.get(line.substring(5)), HeadlessTOS.screenText(shown()).getBytes(StandardCharsets.UTF_8)); break;
      case "quit": quit = true; break;
      default: System.err.println("[terminal] unknown command: " + line);
    }
  }
  static boolean restart;

  static boolean start(Machine m) {
    switchedOff = false;
    notice = "";
    dirty = true;
    return m.start();
  }

  // ── The loop ──────────────────────────────────────────────────────
  static int loop() throws Exception {
    Machine m = HeadlessTOS.machine;
    boolean ran = false;
    long next = System.nanoTime();
    while (!quit) {
      long now = System.nanoTime();
      if (now >= next) {
        HeadlessTOS.ws.update();
        for (int i = 0; i < 4 && !pasting.isEmpty(); i++) shown().clipboard(pasting.poll(), HeadlessTOS.USER);
        next += TICK;
        if (now - next > 10 * TICK) next = now;   // the PC slept: do not replay it
        keepEeprom();
        if (m.isRunning()) ran = true;
        else if (restart) { restart = false; start(m); }
        else if (ran && notice.isEmpty()) {
          ran = false;
          String error = m.lastError();
          if (error == null && !switchedOff) return 0;
          notice = (error != null ? "The machine stopped: " + error.split("\n")[0] : "The machine is off.")
              + "  Ctrl+] then P: power on, Q: quit";
          dirty = true;
        }
      }
      render();
      String line = commands.poll(Math.max(1, Math.min(10, (next - System.nanoTime()) / 1_000_000)),
          TimeUnit.MILLISECONDS);
      if (line == null) continue;
      for (; line != null; line = commands.poll()) obey(line);
      // A key waits for the next tick to wake the machine. Take that tick now
      // and the one after it on time: the clock stays right, the key is not
      // held up. Only the tick that is already due within its 50 ms.
      if (next - System.nanoTime() < TICK) {
        HeadlessTOS.ws.update();
        next += TICK;
      }
    }
    return 10;
  }

  static int[] size(String s) {
    String[] a = s.split("x");
    return new int[] { Integer.parseInt(a[0]), Integer.parseInt(a[1]) };
  }

  public static void main(String[] args) throws Exception {
    out = new FileOutputStream(FileDescriptor.out);
    System.setOut(System.err);
    int code = 70;
    try {
      int[] term = size(HeadlessTOS.opt(args, "--term", "80x25"));
      termW = term[0];
      termH = term[1];
      boolean t1 = HeadlessTOS.opt(args, "--profile", "t3").equals("t1");
      capW = t1 ? 50 : 160;
      capH = t1 ? 16 : 50;
      HeadlessTOS.prepare(args);

      codeFile = Paths.get(HeadlessTOS.opt(args, "--bios", null));
      savedCode = Files.readAllBytes(codeFile);
      String data = HeadlessTOS.opt(args, "--eeprom-data", null);
      if (data != null) {
        dataFile = Paths.get(data);
        if (Files.exists(dataFile)) HeadlessTOS.mainEeprom.volatileData_$eq(Files.readAllBytes(dataFile));
      }
      String exact = HeadlessTOS.opt(args, "--size", null);
      if (exact != null) {
        fixedSize = true;
        int[] want = size(exact);
        int w = termW, h = termH;
        termW = want[0];
        termH = want[1];
        fit();
        termW = w;
        termH = h;
      } else {
        fit();
      }
      forgetFront();
      if (!HeadlessTOS.flag(args, "--mute")) EventBus.subscribe(new Beeper());

      Thread reader = new Thread(() -> {
        try (BufferedReader in = new BufferedReader(new InputStreamReader(System.in, StandardCharsets.UTF_8))) {
          for (String l; (l = in.readLine()) != null; ) commands.add(l);
        } catch (Exception e) {
          System.err.println("[terminal] stdin: " + e);
        }
        commands.add("quit");
      }, "commands");
      reader.setDaemon(true);
      reader.start();

      if (start(HeadlessTOS.machine)) {
        code = loop();
      } else {
        System.err.println("[terminal] the machine would not start: " + HeadlessTOS.machine.lastError());
        code = 3;
      }
      if (HeadlessTOS.machine.isRunning()) HeadlessTOS.machine.stop();
      HeadlessTOS.ws.update();
      keepEeprom();
      Ocelot.shutdown();
    } catch (Throwable e) {
      e.printStackTrace();
    }
    System.err.flush();
    // Not exit(): a shutdown hook that hangs would leave the console raw.
    Runtime.getRuntime().halt(code);
  }
}
