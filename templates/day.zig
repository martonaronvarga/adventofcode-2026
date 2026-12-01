const std = @import("std");
const aoc = @import("aoc.zig");
const Allocator = std.mem.Allocator;

pub fn part1(allocator: Allocator, input: []const u8) !i64 {
    _ = allocator;
    _ = input;
    // TODO: solve part 1.
    return error.NotImplemented;
}

pub fn part2(allocator: Allocator, input: []const u8) !i64 {
    _ = allocator;
    _ = input;
    // TODO: solve part 2.
    return error.NotImplemented;
}

pub fn main(init: std.process.Init) !void {
    try aoc.run(init, part1, part2);
}

// Replace with tests using the puzzle's example when available.
// test "part 1 example" {
//     const sample = "...";
//     try std.testing.expectEqual(@as(i64, 42), try part1(std.testing.allocator, sample));
// }

test {
    _ = aoc;
}
