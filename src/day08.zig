const std = @import("std");
const aoc = @import("aoc.zig");
const Allocator = std.mem.Allocator;

const part2_offset: u64 = 100_000_000_000_000;

const Params = struct {
    seed: []const u8,
    start: u64,
    length: usize,
};

fn parseInput(input: []const u8) !Params {
    var seed: ?[]const u8 = null;
    var start: ?u64 = null;
    var length: ?usize = null;

    var lines = std.mem.tokenizeAny(u8, input, "\r\n");
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t");
        if (std.mem.startsWith(u8, line, "Seed:")) {
            seed = std.mem.trim(u8, line["Seed:".len..], " \t");
        } else if (std.mem.startsWith(u8, line, "Password start:")) {
            const val = std.mem.trim(u8, line["Password start:".len..], " \t");
            start = try std.fmt.parseInt(u64, val, 10);
        } else if (std.mem.startsWith(u8, line, "Password length:")) {
            const val = std.mem.trim(u8, line["Password length:".len..], " \t");
            length = try std.fmt.parseInt(usize, val, 10);
        }
    }

    const s = seed orelse return error.InvalidInput;
    const st = start orelse return error.InvalidInput;
    const len = length orelse return error.InvalidInput;
    if (s.len < 2 or st == 0) return error.InvalidInput;

    return .{
        .seed = s,
        .start = st,
        .length = len,
    };
}

fn isqrt(n: u128) u64 {
    if (n < 2) return @intCast(n);
    var x: u128 = @as(u128, 1) << @intCast((128 - @clz(n) + 1) / 2);
    while (true) {
        const y = (x + n / x) / 2;
        if (y >= x) return @intCast(x);
        x = y;
    }
}

fn charAt(seed: []const u8, target_idx: u64) u8 {
    const l0: u64 = seed.len;
    var idx = target_idx;

    while (idx >= l0) {
        const d: u128 = idx - l0;
        const n: u64 = (isqrt(8 * d + 1) + 1) / 2;
        const prev_len: u64 = l0 + (n - 1) * n / 2;
        const k: u64 = idx - prev_len;
        idx = 2 * n - 2 - k;
    }

    return seed[@intCast(idx)];
}

fn extractPassword(allocator: Allocator, seed: []const u8, start: u64, length: usize) ![]u8 {
    const password = try allocator.alloc(u8, length);
    errdefer allocator.free(password);

    const base_idx = start - 1;
    for (password, 0..) |*ch, i| {
        ch.* = charAt(seed, base_idx + i);
    }

    return password;
}

pub fn part1(allocator: Allocator, input: []const u8) ![]u8 {
    const params = try parseInput(input);
    return extractPassword(allocator, params.seed, params.start, params.length);
}

pub fn part2(allocator: Allocator, input: []const u8) ![]u8 {
    const params = try parseInput(input);
    const shifted_start = try std.math.add(u64, params.start, part2_offset);
    return extractPassword(allocator, params.seed, shifted_start, params.length);
}

pub fn main(init: std.process.Init) !void {
    try aoc.run(init, part1, part2);
}

test "part 1 example" {
    const sample =
        \\Seed: abcde
        \\Password start: 60
        \\Password length: 8
    ;
    const actual = try part1(std.testing.allocator, sample);
    defer std.testing.allocator.free(actual);
    try std.testing.expectEqualStrings("dceacbed", actual);
}

test "part 2 example" {
    const sample =
        \\Seed: abcde
        \\Password start: 60
        \\Password length: 8
    ;
    const actual = try part2(std.testing.allocator, sample);
    defer std.testing.allocator.free(actual);
    try std.testing.expectEqualStrings("edebcaac", actual);
}

test {
    _ = aoc;
}
