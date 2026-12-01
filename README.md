# advent of code 2026

## setup

requires nix with flakes enabled

```sh
git init
git add .
nix flake lock
git add flake.lock
nix develop
zig version
zls --version
./aoc test
```

`direnv allow` if you use direnv


## workflow

```sh
./aoc new 1
# paste your personal input into inputs/day01.txt
# paste the example input into examples/day01.txt
$EDITOR src/day01.zig
./aoc run 1 --sample --part 1
./aoc run 1 --part 1
./aoc run 1
./aoc test 1
```

| command | behavior |
| --- | --- |
| `./aoc new 2` | create day 2's source, personal input and example files |
| `./aoc run 2` | run both parts against personal input |
| `./aoc run 2 --sample` | run both parts against example input |
| `./aoc run 2 --part 2` | run only part 2 |
| `./aoc run 2 --input /tmp/custom.txt` | use another file (relative paths also work) |
| `./aoc run 2 --release` | use zig's fast optimization mode (disables safety checks) |
| `./aoc test 2` | run that day's tests, including imported helper tests |
| `./aoc test` | run helper tests and all created day modules |
| `./aoc fmt` | format source and templates |

use zig directly too:

```sh
zig run src/day01.zig -- inputs/day01.txt both
zig test src/day01.zig
zig fmt src
```

## writing a solution

each part receives an allocator and immutable raw input. return an error union
containing the answer. the default type is `!i64`; you can change it to `!u64`,
`!u128`, `![]const u8`, etc. the runner formats byte slices as text and other
values using zig's generic formatter. each part uses a separate arena, so any
allocations made through its allocator are reclaimed after that part. the
runner reads the input once and imposes a 64 MiB input size limit.

unsolved parts return `error.NotImplemented`, other errors propagate normally.

example:

```zig
pub fn part1(allocator: Allocator, input: []const u8) !i64 {
    _ = allocator;
    var it = aoc.lines(input);
    var total: i64 = 0;
    while (it.next()) |line| {
        total += try aoc.int(i64, line);
    }
    return total;
}
```

add a test at the bottom of the day's file:

```zig
test "part 1 example" {
    try std.testing.expectEqual(
        @as(i64, 6),
        try part1(std.testing.allocator, "1\n2\n3\n"),
    );
}
```

## shared parsing helpers (`src/aoc.zig`)

| Helper | Example | Notes |
| --- | --- | --- |
| `lines` | `var it = aoc.lines(input);` | preserves internal blank lines, handles LF and CRLF, no phantom terminal line |
| `words` | `var it = aoc.words(line);` | ASCII whitespace tokenization |
| `split` | `var it = aoc.split(line, ',');` | preserves empty fields |
| `trim` | `aoc.trim(line)` | strip leading/trailing ASCII whitespace |
| `int` | `try aoc.int(i64, token)` | decimal parse with overflow and invalid-character errors |
| `ints` | `try aoc.ints(i64, allocator, line, ',')` | delimited integer slice; rejects malformed fields |
| `wordInts` | `try aoc.wordInts(i64, allocator, line)` | whitespace-separated integer slice |
| `grid` | `try aoc.grid(allocator, input)` | rectangular byte grid; rejects empty or ragged grids |

all iterators borrow the original input. `ints` and `wordInts` allocate an
owned slice; `grid` allocates row views, borrowing the row contents. grid
coordinates are zero-based, `grid.at(x, y)`; `width` counts bytes.

## design decisions

- one independent source file per day. no registry to maintain or edits to a
  build configuration every morning.
- direct `zig run` and `zig test` rather than a custom `build.zig`; the shell
  runner is just convenience. No external Zig libraries or frameworks.
- debug mode by default, with runtime safety checks intact.
