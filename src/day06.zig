const std = @import("std");
const aoc = @import("aoc.zig");
const Allocator = std.mem.Allocator;

const Position = struct {
    x: i64,
    y: i64,
};

const Anchor = struct {
    id: i64,
    position: Position,
};

const WideVector = struct {
    x: i128,
    y: i128,

    fn between(from: Position, to: Position) WideVector {
        return .{
            .x = @as(i128, to.x) - from.x,
            .y = @as(i128, to.y) - from.y,
        };
    }

    fn cross(self: WideVector, other: WideVector) i128 {
        return self.x * other.y - self.y * other.x;
    }

    fn dot(self: WideVector, other: WideVector) i128 {
        return self.x * other.x + self.y * other.y;
    }
};

const Light = struct {
    id: i64,
    neighbors: [4]usize = undefined,
    degree: usize = 0,
};

const Graph = struct {
    lights: std.ArrayList(Light) = .empty,
    indices: std.AutoHashMapUnmanaged(i64, usize) = .empty,

    pub fn deinit(self: *Graph, allocator: Allocator) void {
        self.lights.deinit(allocator);
        self.indices.deinit(allocator);
    }

    fn getOrAdd(self: *Graph, allocator: Allocator, id: i64) !usize {
        if (self.indices.get(id)) |index| return index;

        const index = self.lights.items.len;
        try self.lights.append(allocator, .{ .id = id });
        errdefer _ = self.lights.pop();

        try self.indices.put(allocator, id, index);
        return index;
    }

    fn connect(self: *Graph, a: usize, b: usize) !void {
        if (a == b) return error.SelfConnection;

        const left = &self.lights.items[a];
        const right = &self.lights.items[b];

        for (left.neighbors[0..left.degree]) |neighbor| {
            if (neighbor == b) return;
        }

        if (left.degree == 4 or right.degree == 4)
            return error.TooManyConnections;

        left.neighbors[left.degree] = b;
        left.degree += 1;
        right.neighbors[right.degree] = a;
        right.degree += 1;
    }

    pub fn parse(allocator: Allocator, input: []const u8) !Graph {
        var graph: Graph = .{};
        errdefer graph.deinit(allocator);

        var lines = aoc.lines(input);
        while (lines.next()) |raw_line| {
            const line = aoc.trim(raw_line);
            if (line.len == 0) continue;

            var halves = aoc.split(line, '-');
            const left = halves.next().?;
            const right = halves.next() orelse return error.InvalidConnection;
            if (halves.next() != null) return error.InvalidConnection;

            const id = try aoc.int(i64, left);
            if (id < 0) return error.InvalidLightId;
            const a = try graph.getOrAdd(allocator, id);

            if (aoc.trim(right).len == 0) continue;

            var neighbors = aoc.split(right, ',');
            while (neighbors.next()) |text| {
                const neighbor_id = try aoc.int(i64, text);
                if (neighbor_id < 0) return error.InvalidLightId;
                const b = try graph.getOrAdd(allocator, neighbor_id);
                try graph.connect(a, b);
            }
        }

        if (graph.lights.items.len == 0) return error.EmptyInput;
        return graph;
    }

    fn distancesFrom(
        self: *const Graph,
        allocator: Allocator,
        start: usize,
    ) ![]i64 {
        const n = self.lights.items.len;
        const distance = try allocator.alloc(i64, n);
        errdefer allocator.free(distance);
        for (distance) |*d| d.* = -1;

        const queue = try allocator.alloc(usize, n);
        defer allocator.free(queue);
        var head: usize = 0;
        var tail: usize = 1;

        distance[start] = 0;
        queue[0] = start;

        while (head < tail) : (head += 1) {
            const index = queue[head];
            const light = self.lights.items[index];

            for (light.neighbors[0..light.degree]) |neighbor| {
                if (distance[neighbor] != -1) continue;

                distance[neighbor] = distance[index] + 1;
                queue[tail] = neighbor;
                tail += 1;
            }
        }

        if (tail != n) return error.DisconnectedGraph;
        return distance;
    }

    pub fn center(self: *const Graph, allocator: Allocator) !i64 {
        const n = self.lights.items.len;
        if (n == 0) return error.EmptyInput;

        const distance = try allocator.alloc(?usize, n);
        defer allocator.free(distance);
        for (distance) |*d| d.* = null;

        const queue = try allocator.alloc(usize, n);
        defer allocator.free(queue);
        var head: usize = 0;
        var tail: usize = 0;

        for (self.lights.items, 0..) |light, index| {
            if (light.degree < 4) {
                distance[index] = 0;
                queue[tail] = index;
                tail += 1;
            }
        }

        if (tail == 0) return error.InvalidGrid;

        while (head < tail) : (head += 1) {
            const index = queue[head];
            const light = self.lights.items[index];

            for (light.neighbors[0..light.degree]) |neighbor| {
                if (distance[neighbor] != null) continue;

                distance[neighbor] = distance[index].? + 1;
                queue[tail] = neighbor;
                tail += 1;
            }
        }

        if (tail != n) return error.InvalidGrid;

        var best_index: usize = 0;
        var best_distance: usize = 0;
        var best_count: usize = 0;

        for (distance, 0..) |maybe_distance, index| {
            const d = maybe_distance.?;
            if (best_count == 0 or d > best_distance) {
                best_index = index;
                best_distance = d;
                best_count = 1;
            } else if (d == best_distance) {
                best_count += 1;
            }
        }

        if (best_count != 1) return error.NoUniqueCenter;
        return self.lights.items[best_index].id;
    }
};

fn localPosition(d0: i64, d1: i64, span: i64) !Position {
    const twice_x = d0 - d1 + span;
    if (twice_x < 0 or @rem(twice_x, 2) != 0)
        return error.InvalidGrid;

    const x = @divExact(twice_x, 2);
    const y = d0 - x;
    if (x > span or y < 0 or y > span)
        return error.InvalidGrid;

    return .{ .x = x, .y = y };
}

fn placePosition(
    local: [3]Position,
    world: [3]Position,
    target: Position,
) !Position {
    const u = WideVector.between(local[0], local[1]);
    const v = WideVector.between(local[0], local[2]);
    const a = WideVector.between(world[0], world[1]);
    const b = WideVector.between(world[0], world[2]);

    const determinant = u.cross(v);
    if (determinant == 0) return error.CollinearAnchors;

    const x_axis: WideVector = .{
        .x = a.x * v.y - b.x * u.y,
        .y = a.y * v.y - b.y * u.y,
    };
    const y_axis: WideVector = .{
        .x = b.x * u.x - a.x * v.x,
        .y = b.y * u.x - a.y * v.x,
    };

    const squared_length = x_axis.dot(x_axis);
    if (squared_length == 0 or
        x_axis.dot(y_axis) != 0 or
        squared_length != y_axis.dot(y_axis))
        return error.InconsistentAnchors;

    const offset = WideVector.between(local[0], target);
    const x_numerator = @as(i128, world[0].x) * determinant +
        x_axis.x * offset.x + y_axis.x * offset.y;
    const y_numerator = @as(i128, world[0].y) * determinant +
        x_axis.y * offset.x + y_axis.y * offset.y;

    if (@rem(x_numerator, determinant) != 0 or
        @rem(y_numerator, determinant) != 0)
        return error.NonIntegralCoordinates;

    return .{
        .x = std.math.cast(i64, @divExact(x_numerator, determinant)) orelse
            return error.Overflow,
        .y = std.math.cast(i64, @divExact(y_numerator, determinant)) orelse
            return error.Overflow,
    };
}

fn locateLight(
    allocator: Allocator,
    input: []const u8,
    anchors: [3]Anchor,
    target_id: i64,
) !Position {
    var graph = try Graph.parse(allocator, input);
    defer graph.deinit(allocator);

    const target = graph.indices.get(target_id) orelse
        return error.MissingLight;

    const origin = for (graph.lights.items, 0..) |light, index| {
        if (light.degree == 2) break index;
    } else return error.InvalidGrid;

    const d0 = try graph.distancesFrom(allocator, origin);
    defer allocator.free(d0);

    var adjacent: ?usize = null;
    for (graph.lights.items, 0..) |light, index| {
        if (index == origin or light.degree != 2) continue;
        if (adjacent == null or d0[index] < d0[adjacent.?]) {
            adjacent = index;
        }
    }

    const second_corner = adjacent orelse return error.InvalidGrid;
    const span = d0[second_corner];
    const d1 = try graph.distancesFrom(allocator, second_corner);
    defer allocator.free(d1);

    var local: [3]Position = undefined;
    var world: [3]Position = undefined;
    for (anchors, 0..) |anchor, i| {
        const index = graph.indices.get(anchor.id) orelse
            return error.MissingLight;

        local[i] = try localPosition(d0[index], d1[index], span);
        world[i] = anchor.position;
    }

    const position = try localPosition(d0[target], d1[target], span);
    return placePosition(local, world, position);
}

pub fn part1(allocator: Allocator, input: []const u8) !i64 {
    var graph = try Graph.parse(allocator, input);
    defer graph.deinit(allocator);
    return graph.center(allocator);
}

pub fn part2(allocator: Allocator, input: []const u8) ![]const u8 {
    const position = try locateLight(allocator, input, .{
        .{ .id = 1, .position = .{ .x = 47, .y = 30 } },
        .{ .id = 2, .position = .{ .x = 29, .y = 59 } },
        .{ .id = 3, .position = .{ .x = 56, .y = 35 } },
    }, 2026);

    return std.fmt.allocPrint(
        allocator,
        "{d},{d}",
        .{ position.x, position.y },
    );
}

pub fn main(init: std.process.Init) !void {
    try aoc.run(init, part1, part2);
}

const sample =
    \\7-8
    \\6-9,8
    \\1-4,6
    \\5-7,6,2
    \\9-2,4
    \\3-1
    \\8-3
;

test "part 1 example" {
    try std.testing.expectEqual(
        @as(i64, 6),
        try part1(std.testing.allocator, sample),
    );
}

test "duplicate and reversed connections do not change degrees" {
    const input = sample ++ "\n8-7,7\n7-8\n4-1,9\n";
    try std.testing.expectEqual(
        @as(i64, 6),
        try part1(std.testing.allocator, input),
    );
}

test "single light and CRLF whitespace" {
    try std.testing.expectEqual(
        @as(i64, 42),
        try part1(std.testing.allocator, "\r\n 42- \r\n"),
    );
}

test "an even square has no unique center" {
    const input = "10-20,30\n20-40\n30-40\n";
    try std.testing.expectError(
        error.NoUniqueCenter,
        part1(std.testing.allocator, input),
    );
}

test "reject empty input and a fifth neighbor" {
    try std.testing.expectError(
        error.EmptyInput,
        part1(std.testing.allocator, "\n\r\n"),
    );
    try std.testing.expectError(
        error.TooManyConnections,
        part1(std.testing.allocator, "1-2,3,4,5,6"),
    );
}

test "part 2 example uses its own anchors and target" {
    const position = try locateLight(std.testing.allocator, sample, .{
        .{ .id = 1, .position = .{ .x = 11, .y = 20 } },
        .{ .id = 2, .position = .{ .x = 10, .y = 22 } },
        .{ .id = 3, .position = .{ .x = 12, .y = 20 } },
    }, 7);

    try std.testing.expectEqualDeep(Position{ .x = 12, .y = 22 }, position);
}

test "rotation with a five-unit wire length" {
    const position = try locateLight(std.testing.allocator, sample, .{
        .{ .id = 1, .position = .{ .x = 6, .y = 23 } },
        .{ .id = 2, .position = .{ .x = 16, .y = 28 } },
        .{ .id = 3, .position = .{ .x = 2, .y = 26 } },
    }, 7);

    try std.testing.expectEqualDeep(Position{ .x = 8, .y = 34 }, position);
}

test "reject anchors that would distort the square cells" {
    try std.testing.expectError(
        error.InconsistentAnchors,
        locateLight(std.testing.allocator, sample, .{
            .{ .id = 1, .position = .{ .x = 11, .y = 20 } },
            .{ .id = 2, .position = .{ .x = 10, .y = 23 } },
            .{ .id = 3, .position = .{ .x = 12, .y = 20 } },
        }, 7),
    );
}

test {
    _ = aoc;
}
