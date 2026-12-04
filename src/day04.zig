const std = @import("std");
const aoc = @import("aoc.zig");
const Allocator = std.mem.Allocator;

fn isPeriod(
    barcode: []const u8,
    pattern: []u8,
) bool {
    for (pattern) |*slot| {
        slot.* = '?';
    }

    for (barcode, 0..) |char, i| {
        if (char == '?') continue;

        const j = i % pattern.len;

        if (pattern[j] == '?') {
            pattern[j] = char;
        } else if (pattern[j] != char) {
            return false;
        }
    }

    return true;
}

fn minimumPeriod(
    allocator: Allocator,
    barcode: []const u8,
) !usize {
    if (barcode.len == 0) return 0;

    const buffer = try allocator.alloc(u8, barcode.len);
    defer allocator.free(buffer);

    for (1..barcode.len + 1) |period| {
        if (isPeriod(barcode, buffer[0..period])) {
            return period;
        }
    }

    unreachable;
}

pub fn part1(allocator: Allocator, input: []const u8) !i64 {
    var lines = aoc.lines(input);
    var total: i64 = 0;

    while (lines.next()) |line| {
        const barcode = aoc.trim(line);

        if (barcode.len == 0) continue;

        const period = try minimumPeriod(allocator, barcode);
        total += @intCast(period);
    }

    return total;
}

pub fn part2(allocator: Allocator, input: []const u8) !i64 {
    const barcode = try allocator.alloc(u8, input.len);
    defer allocator.free(barcode);

    var len: usize = 0;

    for (input) |char| {
        if (char == '\n' or char == '\r') continue;

        barcode[len] = char;
        len += 1;
    }

    return @intCast(try minimumPeriod(allocator, barcode[0..len]));
}

pub fn main(init: std.process.Init) !void {
    try aoc.run(init, part1, part2);
}

test "individual barcodes" {
    const allocator = std.testing.allocator;

    try std.testing.expectEqual(
        3,
        try minimumPeriod(allocator, "rgbrgbrgbr"),
    );
    try std.testing.expectEqual(
        2,
        try minimumPeriod(allocator, "?rv"),
    );
    try std.testing.expectEqual(
        5,
        try minimumPeriod(allocator, "o??v???y"),
    );
    try std.testing.expectEqual(
        4,
        try minimumPeriod(allocator, "??bg?v??"),
    );
    try std.testing.expectEqual(
        1,
        try minimumPeriod(allocator, "??b?????"),
    );
    try std.testing.expectEqual(
        1,
        try minimumPeriod(allocator, "???"),
    );
}

test "part 1 example" {
    const sample =
        \\rgbrgbrgbr
        \\?rv
        \\o??v???y
        \\??bg?v??
        \\??b?????
        \\???
    ;

    try std.testing.expectEqual(
        16,
        try part1(std.testing.allocator, sample),
    );
}
