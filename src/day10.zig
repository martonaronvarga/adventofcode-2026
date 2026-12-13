const std = @import("std");
const aoc = @import("aoc.zig");
const Allocator = std.mem.Allocator;

pub fn part1(allocator: Allocator, input: []const u8) !u64 {
    return solve(allocator, input, false);
}

pub fn part2(allocator: Allocator, input: []const u8) !u64 {
    return solve(allocator, input, true);
}

fn solve(allocator: Allocator, input: []const u8, comptime simultaneous: bool) !u64 {
    var product: u64 = 1;
    var lines = aoc.lines(input);
    while (lines.rest.len != 0) {
        const block = lines.rest;
        const first = lines.next().?;
        if (first.len == 0) continue;
        var height: usize = 1;
        while (lines.next()) |row| {
            if (row.len == 0) break;
            if (row.len != first.len) return error.RaggedGrid;
            height += 1;
        }
        const moves = try region(allocator, block, first.len, height, simultaneous);
        product = try std.math.mul(u64, product, moves);
    }
    return product;
}

const Maze = struct {
    tiles: []u8,
    seen: []u32,
    queue: []u32,
    stride: u32,
    epoch: u32 = 0,

    fn bfs(m: *Maze, start: u32, distances: ?[]u32) !u32 {
        m.epoch += 1;
        m.queue[0] = start;
        m.seen[start] = m.epoch;
        var head: usize = 0;
        var tail: usize = 1;
        var depth: u32 = 0;
        while (head < tail) : (depth += 1) {
            const end = tail;
            while (head < end) : (head += 1) {
                const p = m.queue[head];
                if (distances) |d| {
                    d[p] = depth;
                } else if (m.tiles[p] == 'S' or m.tiles[p] == 's') {
                    if (m.tiles[p] == 's') return error.Contested;
                    m.tiles[p] = 's';
                    return depth;
                }
                inline for (.{ p - 1, p + 1, p - m.stride, p + m.stride }) |n| {
                    if (m.seen[n] < m.epoch) {
                        m.seen[n] = m.epoch;
                        m.queue[tail] = n;
                        tail += 1;
                    }
                }
            }
        }
        if (distances != null) return 0;
        return error.Unreachable;
    }
};

fn region(allocator: Allocator, input: []const u8, width: usize, height: usize, comptime simultaneous: bool) !u64 {
    const stride = width + 2;
    const size = stride * (height + 2);
    var buffer: [8192 * 9]u8 align(4) = undefined;
    var fixed = std.heap.FixedBufferAllocator.init(&buffer);
    const scratch = if (size <= 8192) fixed.allocator() else allocator;
    const seen = try scratch.alloc(u32, size);
    defer scratch.free(seen);
    const queue = try scratch.alloc(u32, size);
    defer scratch.free(queue);
    const tiles = try scratch.alloc(u8, size);
    defer scratch.free(tiles);

    @memset(tiles[0..stride], '#');
    var rows = aoc.lines(input);
    var offset = stride;
    for (0..height) |_| {
        const row = rows.next().?;
        tiles[offset] = '#';
        @memcpy(tiles[offset + 1 ..][0..width], row);
        tiles[offset + stride - 1] = '#';
        offset += stride;
    }
    @memset(tiles[offset..], '#');
    for (tiles, seen) |tile, *stamp| {
        stamp.* = if (tile == '#') std.math.maxInt(u32) else 0;
    }
    var maze = Maze{ .tiles = tiles, .seen = seen, .queue = queue, .stride = @intCast(stride) };

    if (simultaneous) return broadcast(allocator, &maze);

    var total: u64 = 0;
    var from: usize = 0;
    while (std.mem.findScalarPos(u8, tiles, from, '@')) |start| {
        total += maze.bfs(@intCast(start), null) catch |err| switch (err) {
            error.Contested => return matchShelters(allocator, &maze),
            else => return err,
        };
        from = start + 1;
    }
    return total;
}

const inf = std.math.maxInt(i64) / 2;

fn matchShelters(allocator: Allocator, maze: *Maze) !u64 {
    const robots = std.mem.countScalar(u8, maze.tiles, '@');
    var shelters: std.ArrayList(usize) = .empty;
    defer shelters.deinit(allocator);
    for (maze.tiles, 0..) |tile, i| {
        if (tile == 'S' or tile == 's') try shelters.append(allocator, i);
    }
    const n = shelters.items.len;
    if (robots > n) return error.Unreachable;
    const distances = try allocator.alloc(u32, maze.tiles.len);
    defer allocator.free(distances);
    const cost = try allocator.alloc(i64, robots * n);
    defer allocator.free(cost);
    var row: usize = 0;
    for (maze.tiles, 0..) |tile, start| {
        if (tile != '@') continue;
        _ = try maze.bfs(@intCast(start), distances);
        for (shelters.items, 0..) |s, j| {
            cost[row + j] = if (maze.seen[s] == maze.epoch) distances[s] else inf;
        }
        row += n;
    }

    const Column = struct {
        robot: usize = 0,
        potential: i64 = 0,
        slack: i64 = inf,
        prev: usize = 0,
        used: bool = false,
    };
    const cols = try allocator.alloc(Column, n + 1);
    defer allocator.free(cols);
    @memset(cols, .{});
    const potential = try allocator.alloc(i64, robots + 1);
    defer allocator.free(potential);
    @memset(potential, 0);
    for (1..robots + 1) |robot| {
        cols[0].robot = robot;
        for (cols) |*c| {
            c.slack = inf;
            c.used = false;
        }
        var j: usize = 0;
        while (cols[j].robot != 0) {
            cols[j].used = true;
            const i = cols[j].robot;
            var delta: i64 = inf;
            var next: usize = 0;
            for (cols[1..], 1..) |*c, k| {
                if (c.used) continue;
                const d = cost[(i - 1) * n + k - 1];
                if (d != inf) {
                    const slack = d - potential[i] - c.potential;
                    if (slack < c.slack) {
                        c.slack = slack;
                        c.prev = j;
                    }
                }
                if (c.slack < delta) {
                    delta = c.slack;
                    next = k;
                }
            }
            if (delta == inf) return error.Unreachable;
            for (cols) |*c| {
                if (c.used) {
                    potential[c.robot] += delta;
                    c.potential -= delta;
                } else if (c.slack != inf) c.slack -= delta;
            }
            j = next;
        }
        while (j != 0) {
            const prev = cols[j].prev;
            cols[j].robot = cols[prev].robot;
            j = prev;
        }
    }
    return @intCast(-cols[0].potential);
}

const Move = [4]u32;
const Robot = struct {
    moves: []Move,
    goals: []const u32,
    tree: bool,
};

fn broadcast(backing: Allocator, maze: *Maze) !u64 {
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const alloc = arena.allocator();
    const robots = try alloc.alloc(Robot, std.mem.countScalar(u8, maze.tiles, '@'));
    if (robots.len == 0) return 0;
    if (robots.len == 1) return try maze.bfs(@intCast(std.mem.findScalar(u8, maze.tiles, '@').?), null);
    const moves = try alloc.alloc(Move, maze.tiles.len);
    var used: usize = 0;
    var count: usize = 0;
    for (maze.tiles, 0..) |tile, start| {
        if (tile != '@') continue;
        var goals: std.ArrayList(u32) = .empty;
        const graph = moves[used..];
        maze.queue[0] = @intCast(start);
        maze.seen[start] = 1;
        var size: u32 = 1;
        var i: u32 = 0;
        var edges: usize = 0;
        while (i < size) : (i += 1) {
            const p = maze.queue[i];
            if (maze.tiles[p] == 'S') try goals.append(alloc, i);
            if (p != start and maze.tiles[p] == '@') return solveShared(alloc, maze, robots.len);
            inline for (.{ p - 1, p + 1, p - maze.stride, p + maze.stride }, 0..) |n, d| {
                if (maze.seen[n] == std.math.maxInt(u32)) {
                    graph[i][d] = i;
                } else {
                    if (maze.seen[n] == 0) {
                        maze.queue[size] = n;
                        size += 1;
                        maze.seen[n] = size;
                    }
                    graph[i][d] = maze.seen[n] - 1;
                    edges += 1;
                }
            }
        }
        if (goals.items.len == 0) return error.Unreachable;
        robots[count] = .{ .moves = graph[0..size], .goals = goals.items, .tree = edges == 2 * (size - 1) };
        count += 1;
        used += size;
    }
    if (robots.len == 2 and robots[0].tree and robots[1].tree and robots[0].goals.len == 1 and robots[1].goals.len == 1)
        return solveTrees(alloc, robots[0], robots[1]);
    return solveGroup(alloc, robots);
}

fn solveShared(alloc: Allocator, maze: *const Maze, count: usize) !u64 {
    const occupied = try alloc.alloc(bool, maze.tiles.len);
    @memset(occupied, false);
    const start = try alloc.alloc(u32, count);
    var found: usize = 0;
    for (maze.tiles, 0..) |tile, i| {
        if (tile != '@') continue;
        start[found] = @intCast(i);
        found += 1;
    }
    var visited: std.StringHashMapUnmanaged(void) = .empty;
    var queue: std.ArrayList([]const u32) = .empty;
    try visited.put(alloc, std.mem.sliceAsBytes(start), {});
    try queue.append(alloc, start);
    var next = try alloc.alloc(u32, count);
    var head: usize = 0;
    var steps: u64 = 0;
    while (head < queue.items.len) {
        const end = queue.items.len;
        steps += 1;
        while (head < end) : (head += 1) {
            const positions = queue.items[head];
            for (0..4) |d| {
                const forward = d % 2 == 1;
                const delta = if (d < 2) 1 else maze.stride;
                var solved = true;
                for (0..count) |j| {
                    const i = if (forward) count - j - 1 else j;
                    const p = positions[i];
                    const n = if (forward) p + delta else p - delta;
                    next[i] = if (occupied[n] or maze.tiles[n] == '#') p else n;
                    occupied[next[i]] = true;
                    solved = solved and maze.tiles[next[i]] == 'S';
                }
                if (solved) return steps;
                for (next) |p| occupied[p] = false;
                if (d >= 2) std.mem.sort(u32, next, {}, std.sort.asc(u32));
                if ((try visited.getOrPut(alloc, std.mem.sliceAsBytes(next))).found_existing) continue;
                try queue.append(alloc, next);
                next = try alloc.alloc(u32, count);
            }
        }
    }
    return error.Unreachable;
}

const Pair = struct {
    a: usize,
    b: usize,
    width: usize,
    costs: []u32,

    fn distance(pair: Pair, state: []const u32) u32 {
        return pair.costs[state[pair.a] * pair.width + state[pair.b]];
    }

    const Predecessors = struct {
        mask: u32,
        positions: [12]u32,

        fn init(moves: Move, p: u32, comptime wait: usize) Predecessors {
            var result: Predecessors = .{ .mask = 0, .positions = undefined };
            inline for (0..3) |mode| {
                inline for (0..4) |d| {
                    const bit = mode * 4 + d;
                    const valid = if (mode == wait) moves[d ^ 1] == p else moves[d] != p;
                    result.positions[bit] = if (mode == wait) p else moves[d];
                    result.mask |= @as(u32, @intFromBool(valid)) << bit;
                }
            }
            return result;
        }
    };

    fn fill(pair: Pair, a: Robot, b: Robot, queue: [][2]u32, scratch: []Predecessors) void {
        const left = scratch[0..a.moves.len];
        const right = scratch[a.moves.len..][0..b.moves.len];
        for (a.moves, 0..) |moves, i| left[i] = Predecessors.init(moves, @intCast(i), 1);
        for (b.moves, 0..) |moves, i| right[i] = Predecessors.init(moves, @intCast(i), 2);
        @memset(pair.costs, unreachable_cost);
        var tail: usize = 0;
        for (a.goals) |x| {
            for (b.goals) |y| {
                pair.costs[x * pair.width + y] = 0;
                queue[tail] = .{ x, y };
                tail += 1;
            }
        }
        var head: usize = 0;
        while (head < tail) : (head += 1) {
            const x, const y = queue[head];
            const next = pair.costs[x * pair.width + y] + 1;
            const ax = &left[x];
            const by = &right[y];
            var choices = ax.mask & by.mask;
            while (choices != 0) : (choices &= choices - 1) {
                const bit = @ctz(choices);
                const px = ax.positions[bit];
                const py = by.positions[bit];
                const cost = &pair.costs[px * pair.width + py];
                if (cost.* != unreachable_cost) continue;
                cost.* = next;
                queue[tail] = .{ px, py };
                tail += 1;
            }
        }
    }
};

const unreachable_cost = std.math.maxInt(u32);
const GroupState = struct {
    positions: []const u32,
    steps: u32,
    estimate: u32,

    fn order(_: void, a: GroupState, b: GroupState) std.math.Order {
        if (a.estimate == b.estimate) return std.math.order(b.steps, a.steps);
        return std.math.order(a.estimate, b.estimate);
    }
};

fn solveGroup(alloc: Allocator, robots: []const Robot) !u64 {
    const pairs = try alloc.alloc(Pair, robots.len * (robots.len - 1) / 2);
    var largest: usize = 0;
    var max_sum: usize = 0;
    var count: usize = 0;
    for (robots, 0..) |a, i| {
        for (robots[0..i], 0..) |b, j| {
            const size = a.moves.len * b.moves.len;
            largest = @max(largest, size);
            max_sum = @max(max_sum, a.moves.len + b.moves.len);
            pairs[count] = .{ .a = i, .b = j, .width = b.moves.len, .costs = try alloc.alloc(u32, size) };
            count += 1;
        }
    }
    const queue = try alloc.alloc([2]u32, largest);
    const scratch = try alloc.alloc(Pair.Predecessors, max_sum);
    var initial: u32 = 0;
    for (pairs) |pair| {
        pair.fill(robots[pair.a], robots[pair.b], queue, scratch);
        if (pair.costs[0] == unreachable_cost) return error.Unreachable;
        initial = @max(initial, pair.costs[0]);
    }
    if (robots.len == 2) return pairs[0].costs[0];

    var open: std.PriorityQueue(GroupState, void, GroupState.order) = .empty;
    var closed: std.StringHashMapUnmanaged(void) = .empty;
    const start = try alloc.alloc(u32, robots.len);
    @memset(start, 0);
    try open.push(alloc, .{ .positions = start, .steps = 0, .estimate = initial });
    const next = try alloc.alloc(u32, robots.len);
    while (open.pop()) |state| {
        const key = std.mem.sliceAsBytes(state.positions);
        if ((try closed.getOrPut(alloc, key)).found_existing) continue;
        if (state.estimate == state.steps) return state.steps;
        for (0..4) |d| {
            for (robots, state.positions, next) |r, p, *n| n.* = r.moves[p][d];
            if (closed.contains(std.mem.sliceAsBytes(next))) continue;
            var bound: u32 = 0;
            for (pairs) |pair| bound = @max(bound, pair.distance(next));
            if (bound == unreachable_cost) continue;
            try open.push(alloc, .{
                .positions = try alloc.dupe(u32, next),
                .steps = state.steps + 1,
                .estimate = state.steps + 1 + bound,
            });
        }
    }
    return error.Unreachable;
}

const Projection = struct {
    remaining: u32,
    detour: u32,

    fn distance(p: Projection) u32 {
        return p.remaining + p.detour;
    }
};

const Route = struct {
    reversed: []const u8,
    projection: []Projection,

    fn build(alloc: Allocator, robot: Robot) !Route {
        const points = try alloc.alloc(Projection, robot.moves.len);
        const path = try alloc.alloc(u8, robot.moves.len);
        @memset(points, .{ .remaining = 0, .detour = 1 });
        var p = robot.goals[0];
        var len: u32 = 0;
        while (true) {
            points[p] = .{ .remaining = len, .detour = 0 };
            if (p == 0) break;
            for (robot.moves[p], 0..) |prev, d| {
                if (prev < p) {
                    path[len] = @intCast(d ^ 1);
                    len += 1;
                    p = prev;
                    break;
                }
            }
        }
        for (points, 0..) |*point, i| {
            if (point.detour == 0) continue;
            for (robot.moves[i]) |prev| {
                if (prev < i) {
                    point.* = points[prev];
                    point.detour += 1;
                    break;
                }
            }
        }
        return .{ .reversed = path[0..len], .projection = points };
    }
};

fn supersequenceLengths(alloc: Allocator, a: []const u8, b: []const u8) ![]u32 {
    const stride = b.len + 1;
    const table = try alloc.alloc(u32, (a.len + 1) * stride);
    for (table[0..stride], 0..) |*cell, j| cell.* = @intCast(j);
    for (a, 0..) |x, i| {
        const prev = table[i * stride ..];
        const row = prev[stride..];
        row[0] = @intCast(i + 1);
        for (b, 0..) |y, j| {
            row[j + 1] = 1 + if (x == y) prev[j] else @min(row[j], prev[j + 1]);
        }
    }
    return table;
}

fn solveTrees(alloc: Allocator, a: Robot, b: Robot) !u64 {
    const ra = try Route.build(alloc, a);
    const rb = try Route.build(alloc, b);
    const stride = rb.reversed.len + 1;
    const lengths = try supersequenceLengths(alloc, ra.reversed, rb.reversed);
    const closed = try alloc.alloc(u64, (a.moves.len * b.moves.len + 63) / 64);
    @memset(closed, 0);
    const State = struct { x: u32, y: u32, steps: u32 };
    var buckets: [4]std.ArrayList(State) = @splat(.empty);
    var cost = lengths[lengths.len - 1];
    try buckets[cost % 4].append(alloc, .{ .x = 0, .y = 0, .steps = 0 });
    var pending: usize = 1;
    while (pending != 0) : (cost += 1) {
        while (buckets[cost % 4].pop()) |state| {
            pending -= 1;
            const index = state.x * b.moves.len + state.y;
            const word = &closed[index / 64];
            const mask = @as(u64, 1) << @intCast(index % 64);
            if (word.* & mask != 0) continue;
            word.* |= mask;
            if (state.steps == cost) return cost;
            for (a.moves[state.x], b.moves[state.y]) |x, y| {
                const id = x * b.moves.len + y;
                if (closed[id / 64] & (@as(u64, 1) << @intCast(id % 64)) != 0) continue;
                const px = ra.projection[x];
                const py = rb.projection[y];
                const shared = lengths[px.remaining * stride + py.remaining];
                const bound = @max(px.distance(), py.distance(), shared + @min(px.detour, py.detour));
                const estimate = state.steps + 1 + bound;
                std.debug.assert(estimate >= cost and estimate <= cost + 3);
                try buckets[estimate % 4].append(alloc, .{ .x = x, .y = y, .steps = state.steps + 1 });
                pending += 1;
            }
        }
    }
    return error.Unreachable;
}

pub fn main(init: std.process.Init) !void {
    try aoc.run(init, part1, part2);
}

test "both parts example" {
    const sample =
        \\###################
        \\#@#...#@....#@....#
        \\#.#.#.#.###.#.#####
        \\#...#.#.#.#.#.#...#
        \\#.#####.#.#.#.#.#.#
        \\#....S#...#S#...#S#
        \\###################
        \\
        \\#########################
        \\#@..#.#@....#@..#.#@....#
        \\#.###.#.#####.#.#.#####.#
        \\#.....#.#...#.#.#.#.#...#
        \\#####.#.#.###.###.#.#.###
        \\#....S#....S#....S#....S#
        \\#########################
        \\
        \\#########################
        \\#@..#...#@....#.#@......#
        \\#.#.#.#.#.#####.#.#.#####
        \\#.#...#.#.#.....#.#.....#
        \\#.#######.#.###.#.#####.#
        \\#...#...#.#...#.#.#...#.#
        \\#.#.#.###.###.#.#.###.#.#
        \\#.#....S#.....#S#...#..S#
        \\#########################
    ;
    try std.testing.expectEqual(11424, try part2(std.testing.allocator, sample));
    try std.testing.expectEqual(48384, try part1(std.testing.allocator, sample));
}

test "a contested shelter can require reassigning the first robot" {
    try std.testing.expectEqual(5, try part1(std.testing.allocator, "S...@.S@"));
    try std.testing.expectEqual(4, try part1(std.testing.allocator, "@@SS"));
    try std.testing.expectError(error.Unreachable, part1(std.testing.allocator, "@@S#S"));
}

test "CRLF, open edges and extra shelters" {
    try std.testing.expectEqual(6, try part1(std.testing.allocator, "@.S.S\r\n\r\n@#\r\n..\r\n#S"));
}

test "large map uses heap scratch space" {
    var row: [3002]u8 = @splat('.');
    row[0] = '@';
    row[3001] = 'S';
    try std.testing.expectEqual(3001, try part1(std.testing.allocator, &row));
}

test "unreachable robot and ragged map" {
    try std.testing.expectError(error.Unreachable, part1(std.testing.allocator, "@#S"));
    try std.testing.expectError(error.RaggedGrid, part1(std.testing.allocator, "@.\nS"));
}

test "broadcast moves robots out of shelters and respects blocked directions" {
    const alloc = std.testing.allocator;
    try std.testing.expectEqual(4, try part2(alloc, "@S.#@.S."));
    try std.testing.expectError(error.Unreachable, part2(alloc, "@S#S@"));
    try std.testing.expectEqual(2, try part2(alloc, "@.#@.\r\n.S#.S"));
    try std.testing.expectEqual(2, try part2(alloc, "@@SS"));
    try std.testing.expectEqual(5, try part2(alloc, ".SS\n.S@\n@.@"));
    try std.testing.expectEqual(3, try part2(alloc, "@..S"));
}

test "broadcast pair distances allow multiple shelters" {
    const alloc = std.testing.allocator;
    try std.testing.expectEqual(2, try part2(alloc, "@SS#@.S#@.S"));
    try std.testing.expectError(error.Unreachable, part2(alloc, "@S#S@#@.S"));
}
