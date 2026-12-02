```text
███╗   ███╗ █████╗  ██████╗███╗   ███╗ ██████╗ ███╗   ██╗
████╗ ████║██╔══██╗██╔════╝████╗ ████║██╔═══██╗████╗  ██║
██╔████╔██║███████║██║     ██╔████╔██║██║   ██║██╔██╗ ██║
██║╚██╔╝██║██╔══██║██║     ██║╚██╔╝██║██║   ██║██║╚██╗██║
██║ ╚═╝ ██║██║  ██║╚██████╗██║ ╚═╝ ██║╚██████╔╝██║ ╚████║
╚═╝     ╚═╝╚═╝  ╚═╝ ╚═════╝╚═╝     ╚═╝ ╚═════╝ ╚═╝  ╚═══╝

▁▂▃▅▃▂▃▅▇█▇▅▃▂▁▂▄▆▅▃▂▁▂▃▅▆█▆▅▃▂▁▂▃▄▅▃▂▁▂▃▅▇▆▄▃▂▁▂▃▄▆▇█▇▅▁
       cpu · memory · disk  —  live on your desktop
```

A small macOS app that shows CPU, memory and disk usage in two places:

- **Desktop widget:** a floating panel with a live 60-second CPU chart (user and system time), a memory bar (app, wired, compressed, plus swap) and startup-disk usage. Drag it anywhere. Right-click it for options.
- **Menu bar:** CPU and memory in a choice of seven layouts. The default, *Dual sparkline*, shows 14 seconds of CPU on top and memory below, each with its percentage. Click it to see the full stats and the settings.

Requires macOS 14 or later. There is no Dock icon.

## Build and run

```bash
make install     # build, copy to /Applications and start it
make stop        # quit the running app
make uninstall   # stop it, remove the login item, the app and its settings
make run         # build and run from build/ without installing (for testing)
make dump        # print one CPU/memory/disk reading to the terminal
make clean       # delete build output
```

## Settings (menu bar)

- **Menu bar:** how the menu bar item shows CPU and memory:

  | Layout            | Width   | Shows                                      |
  |-------------------|---------|--------------------------------------------|
  | CPU graph         | ≈ 62 pt | CPU graph and percentage, no memory        |
  | Twin gauges       | ≈ 28 pt | Two level bars and both numbers, stacked   |
  | Rings             | 35 pt   | Two donut gauges marked C and M, no numbers |
  | Stacked text      | ≈ 42 pt | `CPU 19%` over `MEM 62%`                   |
  | Dual sparkline    | ≈ 51 pt | CPU and memory graphs, each with its %     |
  | Icons and numbers | ≈ 72 pt | Chip and memory glyphs with numbers        |
  | Inline text       | ≈ 114 pt | `CPU 19%  MEM 62%` on one line            |

- **Show desktop widget:** turn the floating panel on or off.
- **Keep widget above windows:** when off, the widget sits on the desktop behind your windows, like a native widget.
- **Launch at login:** works best once the app is installed in /Applications.

## Where the numbers come from

| Stat   | Source                                                          | Refresh |
|--------|-----------------------------------------------------------------|---------|
| CPU    | `host_statistics(HOST_CPU_LOAD_INFO)`, tick deltas              | 1 s     |
| Memory | `host_statistics64(HOST_VM_INFO64)`; used = app + wired + compressed, the same as Activity Monitor | 1 s |
| Swap   | `sysctl vm.swapusage`                                           | 1 s     |
| Disk   | `/` volume, "available for important usage", the same as Finder | 10 s    |
