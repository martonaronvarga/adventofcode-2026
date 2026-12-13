const std = @import("std");
const aoc = @import("aoc.zig");
const Allocator = std.mem.Allocator;

const Side = enum { left, right, top, bottom };
const Door = struct { side: Side, offset: u64 = 0 };
const Path = struct { a: Door, b: Door, cost: u64 };
const Layouts = [256]?[]const Path;

const floor = blk: {
    const sides = [_]Side{ .left, .right, .top, .bottom };
    var paths: [6]Path = undefined;
    var index = 0;
    for (sides, 0..) |a, i| {
        for (sides[i + 1 ..]) |b| {
            paths[index] = .{ .a = .{ .side = a }, .b = .{ .side = b }, .cost = 1 };
            index += 1;
        }
    }
    break :blk paths;
};

const Seam = struct {
    vertical: bool,
    line: usize,
    offset: u64,

    fn place(door: Door, x: usize, y: usize, span: u64) Seam {
        const vertical = door.side == .left or door.side == .right;
        const far = door.side == .right or door.side == .bottom;
        return .{
            .vertical = vertical,
            .line = (if (vertical) x else y) + @intFromBool(far),
            .offset = (if (vertical) y else x) * span + door.offset,
        };
    }

    fn outer(s: Seam) Door {
        const side: Side = if (s.vertical)
            (if (s.line == 0) .left else .right)
        else
            (if (s.line == 0) .top else .bottom);
        return .{ .side = side, .offset = s.offset };
    }
};

const Graph = struct {
    const none = std.math.maxInt(usize);
    const Node = struct { first: usize = none, distance: u64 = 0 };
    const Edge = struct { to: usize, cost: u64, next: usize };
    const Visit = struct {
        id: usize,
        cost: u64,

        fn order(_: void, a: Visit, b: Visit) std.math.Order {
            return std.math.order(a.cost, b.cost);
        }
    };

    alloc: Allocator,
    size: usize,
    nodes: std.AutoArrayHashMapUnmanaged(Seam, Node) = .empty,
    edges: std.ArrayList(Edge) = .empty,
    boundary: std.ArrayList(usize) = .empty,
    queue: std.PriorityQueue(Visit, void, Visit.order) = .empty,

    fn vertex(g: *Graph, seam: Seam) !usize {
        const entry = try g.nodes.getOrPut(g.alloc, seam);
        if (!entry.found_existing) {
            entry.value_ptr.* = .{};
            if (seam.line == 0 or seam.line == g.size)
                try g.boundary.append(g.alloc, entry.index);
        }
        return entry.index;
    }

    fn connect(g: *Graph, from: usize, to: usize, cost: u64) !void {
        const first = &g.nodes.values()[from].first;
        try g.edges.append(g.alloc, .{ .to = to, .cost = cost, .next = first.* });
        first.* = g.edges.items.len - 1;
    }

    fn shortestPaths(g: *Graph, start: usize) !void {
        const nodes = g.nodes.values();
        for (nodes) |*node| node.distance = std.math.maxInt(u64);
        nodes[start].distance = 0;
        try g.queue.push(g.alloc, .{ .id = start, .cost = 0 });
        while (g.queue.pop()) |visit| {
            const node = nodes[visit.id];
            if (node.distance != visit.cost) continue;
            var index = node.first;
            while (index != none) {
                const edge = g.edges.items[index];
                index = edge.next;
                const cost = try std.math.add(u64, visit.cost, edge.cost);
                if (cost >= nodes[edge.to].distance) continue;
                nodes[edge.to].distance = cost;
                try g.queue.push(g.alloc, .{ .id = edge.to, .cost = cost });
            }
        }
    }

    fn summarize(g: *Graph, grid: []const u8, span: u64, layouts: *const Layouts) ![]const Path {
        g.nodes.clearRetainingCapacity();
        g.edges.clearRetainingCapacity();
        g.boundary.clearRetainingCapacity();
        for (grid, 0..) |name, i| {
            const paths = layouts[name] orelse return error.UnknownRoom;
            const x = i % g.size;
            const y = i / g.size;
            for (paths) |path| {
                const a = try g.vertex(Seam.place(path.a, x, y, span));
                const b = try g.vertex(Seam.place(path.b, x, y, span));
                try g.connect(a, b, path.cost);
                try g.connect(b, a, path.cost);
            }
        }
        var result: std.ArrayList(Path) = .empty;
        const boundary = g.boundary.items;
        for (boundary, 0..) |a, i| {
            if (i + 1 == boundary.len) break;
            try g.shortestPaths(a);
            for (boundary[i + 1 ..]) |b| {
                const cost = g.nodes.values()[b].distance;
                if (cost == std.math.maxInt(u64)) continue;
                try result.append(g.alloc, .{
                    .a = g.nodes.keys()[a].outer(),
                    .b = g.nodes.keys()[b].outer(),
                    .cost = cost,
                });
            }
        }
        return result.items;
    }
};

const Room = struct { name: u8, recursive: []const u8, mundane: []const u8 };
const Words = std.mem.TokenIterator(u8, .any);

fn diagram(alloc: Allocator, words: *Words, n: usize) ![]const u8 {
    const cells = try alloc.alloc(u8, n * n);
    for (0..n) |i| {
        const row = words.next() orelse return error.MissingRow;
        if (row.len != n) return error.RaggedGrid;
        @memcpy(cells[i * n ..][0..n], row);
    }
    return cells;
}

fn solve(allocator: Allocator, input: []const u8, expansions: usize) !u64 {
    var arena = std.heap.ArenaAllocator.init(allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    var words = aoc.words(input);
    var rooms: std.ArrayList(Room) = .empty;
    var n: usize = 0;
    while (words.next()) |header| {
        const label = words.next() orelse return error.MissingLabel;
        if (!std.mem.eql(u8, header, "Room") or label.len != 4 or label[0] != '"' or
            label[2] != '"' or label[3] != ':') return error.InvalidHeader;
        if (n == 0) n = (words.peek() orelse return error.MissingRow).len;
        const recursive = try diagram(alloc, &words, n);
        const mundane = try diagram(alloc, &words, n);
        try rooms.append(alloc, .{ .name = label[1], .recursive = recursive, .mundane = mundane });
    }

    var graph = Graph{ .alloc = alloc, .size = n };
    var layouts: Layouts = @splat(null);
    layouts['.'] = &floor;
    layouts['#'] = &.{};
    var span: u64 = 1;
    for (0..expansions + 2) |level| {
        var next: Layouts = @splat(null);
        for (rooms.items) |room| {
            if (level == expansions + 1 and room.name != 'T') continue;
            if (next[room.name] != null) return error.DuplicateRoom;
            const grid = if (level == 0) room.mundane else room.recursive;
            next[room.name] = try graph.summarize(grid, span, &layouts);
        }
        layouts = next;
        span = try std.math.mul(u64, span, n);
    }

    var best: u64 = std.math.maxInt(u64);
    for (layouts['T'] orelse return error.MissingRoot) |path| {
        if ((path.a.side == .left and path.b.side == .right) or
            (path.a.side == .right and path.b.side == .left))
            best = @min(best, path.cost);
    }
    if (best == std.math.maxInt(u64)) return error.Unreachable;
    return best - 1;
}

pub fn part1(allocator: Allocator, input: []const u8) !u64 {
    return solve(allocator, input, 8);
}

pub fn part2(_: Allocator, _: []const u8) !u64 {
    return error.NotImplemented;
}

pub fn main(init: std.process.Init) !void {
    try aoc.run(init, part1, part2);
}

test "workshop expansion" {
    const sample =
        \\Room "T":
        \\
        \\92tt9
        \\2929t
        \\TTt2T
        \\ttt29
        \\99t9t
        \\
        \\##.##
        \\##..#
        \\..#..
        \\#...#
        \\##.##
        \\
        \\
        \\Room "t":
        \\
        \\t9tt9
        \\9t2tt
        \\t9t9t
        \\tt22t
        \\9tt29
        \\
        \\##.##
        \\##..#
        \\..#..
        \\#..##
        \\##.##
        \\
        \\
        \\Room "9":
        \\
        \\92229
        \\ttt9t
        \\t2ttt
        \\t9t29
        \\9tt9t
        \\
        \\##.##
        \\###.#
        \\..#..
        \\#.###
        \\##.##
        \\
        \\
        \\Room "2":
        \\
        \\92299
        \\222t2
        \\222t2
        \\9t222
        \\29229
        \\
        \\##.##
        \\#..##
        \\..#..
        \\##..#
        \\##.##
    ;
    const alloc = std.testing.allocator;
    try std.testing.expectEqual(40, try solve(alloc, sample, 0));
    try std.testing.expectEqual(222, try solve(alloc, sample, 1));
    try std.testing.expectEqual(19472200, try part1(alloc, sample));
}

test "only the top row of rooms connects across the workshop" {
    const input =
        \\Room "T":
        \\
        \\TTT
        \\XXX
        \\XXX
        \\
        \\#.#
        \\...
        \\#.#
        \\
        \\Room "X":
        \\
        \\XXX
        \\XXX
        \\XXX
        \\
        \\#.#
        \\.#.
        \\#.#
    ;
    try std.testing.expectEqual(26, try solve(std.testing.allocator, input, 1));
}

test "isolated doorways cannot cross the workshop" {
    const input = "Room \"T\":\r\n\r\nTTT\r\nTTT\r\nTTT\r\n\r\n#.#\r\n.#.\r\n#.#";
    try std.testing.expectError(error.Unreachable, part1(std.testing.allocator, input));
}
