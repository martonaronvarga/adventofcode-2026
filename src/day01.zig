const std = @import("std");
const aoc = @import("aoc.zig");
const Allocator = std.mem.Allocator;

pub fn part1(allocator: Allocator, input: []const u8) !i64 {
    var lines = aoc.lines(input);
    var numbers: std.ArrayList(u32) = .empty;
    var seen: std.ArrayList(u32) = .empty;
    a: while (lines.next()) |line| {
        const num: u32 = try aoc.int(u32, line);
        try numbers.append(allocator, num);

        // unique numbers
        for (seen.items) |s| {
            // if we have seen it before, continue
            if (num == s) continue :a;
        }
        // otherwise register it as seen
        try seen.append(allocator, num);
    }

    const counts = try allocator.alloc(u32, seen.items.len);
    @memset(counts, 0);

    // for all numbers
    for (numbers.items) |num| {
        // we look into what we've seen
        for (seen.items, 0..) |s, j| {
            // if we've seen it before, increment the sights
            if (num == s) {
                counts[j] += 1;
            }
        }
    }

    const indices = try top3(allocator, counts);

    const ids = [3]u32{
        seen.items[indices[0]],
        seen.items[indices[1]],
        seen.items[indices[2]],
    };

    return @as(i64, ids[0]) * ids[1] * ids[2];
}

const Result = struct { id: usize, best: u32, losers: []const Result = &.{} };
const MaxError = Allocator.Error || error{EmptyInput};

fn max(
    allocator: Allocator,
    input: []const u32,
    offset: usize,
) MaxError!Result {
    if (input.len == 0) return error.EmptyInput;
    if (input.len == 1) return .{ .id = offset, .best = input[0] };

    const mid = input.len / 2;

    const left = try max(allocator, input[0..mid], offset);
    const right = try max(allocator, input[mid..], offset + mid);

    const winner = if (left.best >= right.best) left else right;
    const loser = if (left.best >= right.best) right else left;

    // preserve the winner's previous opponents and add the new loser
    const losers = try allocator.alloc(Result, winner.losers.len + 1);

    @memcpy(losers[0..winner.losers.len], winner.losers);
    losers[winner.losers.len] = loser;

    return .{
        .id = winner.id,
        .best = winner.best,
        .losers = losers,
    };
}

fn min(
    allocator: Allocator,
    input: []const u32,
    offset: usize,
) MaxError!Result {
    if (input.len == 0) return error.EmptyInput;
    if (input.len == 1) return .{ .id = offset, .best = input[0] };

    const mid = input.len / 2;

    const left = try min(allocator, input[0..mid], offset);
    const right = try min(allocator, input[mid..], offset + mid);

    const winner = if (left.best <= right.best) left else right;
    const loser = if (left.best <= right.best) right else left;

    // preserve the winner's previous opponents and add the new loser
    const losers = try allocator.alloc(Result, winner.losers.len + 1);

    @memcpy(losers[0..winner.losers.len], winner.losers);
    losers[winner.losers.len] = loser;

    return .{
        .id = winner.id,
        .best = winner.best,
        .losers = losers,
    };
}

fn top3(allocator: Allocator, input: []const u32) ![3]usize {
    if (input.len < 3) return error.InsufficientElements;

    const first = try max(allocator, input, 0);

    var second_idx: usize = 0;

    for (first.losers, 0..) |loser, i| {
        if (loser.best > first.losers[second_idx].best) {
            second_idx = i;
        }
    }

    const second = first.losers[second_idx];

    var third: ?Result = null;

    for (first.losers, 0..) |loser, i| {
        if (i == second_idx) continue;

        if (third == null or loser.best > third.?.best) {
            third = loser;
        }
    }

    for (second.losers) |loser| {
        if (third == null or loser.best > third.?.best) {
            third = loser;
        }
    }

    return .{ first.id, second.id, third.?.id };
}

fn least3(allocator: Allocator, input: []const u32) ![3]usize {
    if (input.len < 3) return error.InsufficientElements;

    const first = try min(allocator, input, 0);

    var second_idx: usize = 0;

    for (first.losers, 0..) |loser, i| {
        if (loser.best < first.losers[second_idx].best) {
            second_idx = i;
        }
    }

    const second = first.losers[second_idx];

    var third: ?Result = null;

    for (first.losers, 0..) |loser, i| {
        if (i == second_idx) continue;

        if (third == null or loser.best < third.?.best) {
            third = loser;
        }
    }

    for (second.losers) |loser| {
        if (third == null or loser.best < third.?.best) {
            third = loser;
        }
    }

    return .{ first.id, second.id, third.?.id };
}

pub fn part2(allocator: Allocator, input: []const u8) !i64 {
    var lines = aoc.lines(input);
    var numbers: std.ArrayList(u32) = .empty;
    var seen: std.ArrayList(u32) = .empty;
    a: while (lines.next()) |line| {
        const num: u32 = try aoc.int(u32, line);
        try numbers.append(allocator, num);

        // unique numbers
        for (seen.items) |s| {
            // if we have seen it before, continue
            if (num == s) continue :a;
        }
        // otherwise register it as seen
        try seen.append(allocator, num);
    }

    const counts = try allocator.alloc(u32, seen.items.len);
    @memset(counts, 0);

    // for all numbers
    for (numbers.items) |num| {
        // we look into what we've seen
        for (seen.items, 0..) |s, j| {
            // if we've seen it before, increment the sights
            if (num == s) {
                counts[j] += 1;
            }
        }
    }

    const indices = try least3(allocator, counts);

    const ids = [3]u32{
        seen.items[indices[0]],
        seen.items[indices[1]],
        seen.items[indices[2]],
    };

    return @as(i64, ids[0]) * ids[1] * ids[2];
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
