const std = @import("std");
const aoc = @import("aoc.zig");
const Allocator = std.mem.Allocator;

const Position = struct {
    x: usize,
    y: usize,
};

const Square = struct {
    origin: Position,
    dx: usize,
    dy: usize,

    pub fn corners(self: Square) [4]Position {
        const x = self.origin.x;
        const y = self.origin.y;

        return .{
            .{ .x = x, .y = y },
            .{ .x = x + self.dx, .y = y + self.dy },
            .{
                .x = x + self.dx - self.dy,
                .y = y + self.dy + self.dx,
            },
            .{
                .x = x - self.dy,
                .y = y + self.dx,
            },
        };
    }
};

const Grid = struct {
    inner: aoc.Grid,

    pub fn init(allocator: Allocator, input: []const u8) !Grid {
        return .{
            .inner = try aoc.grid(allocator, input),
        };
    }

    pub fn deinit(self: Grid, allocator: Allocator) void {
        self.inner.deinit(allocator);
    }

    pub fn isTree(self: Grid, pos: Position) bool {
        return self.inner.at(pos.x, pos.y) == '#';
    }

    pub fn isGround(self: Grid, pos: Position) bool {
        return self.inner.at(pos.x, pos.y) == '.';
    }

    pub fn contains(self: Grid, square: Square) bool {
        const x = square.origin.x;
        const y = square.origin.y;
        const dx = square.dx;
        const dy = square.dy;
        const w = self.inner.width;
        const h = self.inner.height;

        if (x >= w or y >= h or dx == 0) return false;

        return dy <= x and
            dx < w - x and
            dy < h - y and
            dx < h - y - dy;
    }

    pub fn checkSquare(self: Grid, square: Square) bool {
        if (!self.contains(square)) return false;

        for (square.corners()) |corner| {
            if (!self.isTree(corner)) return false;
        }

        return true;
    }

    pub fn countSquares(
        self: Grid,
        allocator: Allocator,
        allow_rotated: bool,
    ) !i64 {
        var trees: std.ArrayList(Position) = .empty;
        defer trees.deinit(allocator);

        for (0..self.inner.height) |y| {
            for (0..self.inner.width) |x| {
                const pos: Position = .{ .x = x, .y = y };

                if (self.isTree(pos)) {
                    try trees.append(allocator, pos);
                }
            }
        }

        var count: i64 = 0;

        for (trees.items, 0..) |a, i| {
            for (trees.items[i + 1 ..]) |b| {
                if (!allow_rotated and b.y != a.y) break;

                if (b.x <= a.x) continue;

                const square: Square = .{
                    .origin = a,
                    .dx = b.x - a.x,
                    .dy = b.y - a.y,
                };

                if (self.checkSquare(square)) {
                    count += 1;
                }
            }
        }

        return count;
    }
};

pub fn part1(allocator: Allocator, input: []const u8) !i64 {
    const grid = try Grid.init(allocator, input);
    defer grid.deinit(allocator);

    return grid.countSquares(allocator, false);
}

pub fn part2(allocator: Allocator, input: []const u8) !i64 {
    const grid = try Grid.init(allocator, input);
    defer grid.deinit(allocator);

    return grid.countSquares(allocator, true);
}

pub fn main(init: std.process.Init) !void {
    try aoc.run(init, part1, part2);
}
