const std = @import("std");
const aoc = @import("aoc.zig");
const Allocator = std.mem.Allocator;

const Waypoint = enum {
    red,
    orange,
    yellow,
    green,
    blue,
    violet,
    pub fn next(self: Waypoint) Waypoint {
        // elementary successor function
        return switch (self) {
            .red => .orange,
            .orange => .yellow,
            .yellow => .green,
            .green => .blue,
            .blue => .violet,
            .violet => .red,
        };
    }
    pub fn previous(self: Waypoint) Waypoint {
        // elementary predecessor function
        return switch (self) {
            .red => .violet,
            .orange => .red,
            .yellow => .orange,
            .green => .yellow,
            .blue => .green,
            .violet => .blue,
        };
    }

    pub fn index(self: Waypoint) usize {
        return switch (self) {
            .red => 0,
            .orange => 1,
            .yellow => 2,
            .green => 3,
            .blue => 4,
            .violet => 5,
        };
    }

    pub fn fromChar(char: u8) !Waypoint {
        return switch (char) {
            'r' => .red,
            'o' => .orange,
            'y' => .yellow,
            'g' => .green,
            'b' => .blue,
            'v' => .violet,
            else => {
                std.debug.print("Invalid character: {d} (0x{x})\n", .{ char, char });
                return error.InvalidWaypoint;
            },
        };
    }
};

const Program = struct {
    counts: [6]usize = @splat(0),

    // methods
    pub fn init(input: []const u8) !Program {
        // construct the multiset
        var program: Program = .{};

        for (input) |char| {
            const waypoint = try Waypoint.fromChar(char);

            program.counts[waypoint.index()] += 1;
        }
        return program;
    }

    pub fn takeBest(
        self: *Program,
        current: Waypoint,
    ) ?Waypoint {
        // consume an instruction if available
        var candidate = current;

        for (0..6) |_| {
            const i = candidate.index();

            if (self.counts[i] > 0) {
                self.counts[i] -= 1;
                return candidate;
            }

            candidate = candidate.previous();
        }
        return null;
    }
};
const Robot = struct {
    current: Waypoint = .red,
    travelled: i64 = 0,

    pub fn step(self: *Robot) void {
        // advance exactly one waypoint
        self.current = self.current.next();
        self.travelled += 1;
    }

    pub fn move(self: *Robot, to: Waypoint) void {
        // execute one program instruction

        // if the target matches self, then we do a cycle
        // which is an identity but travels 6
        if (self.current == to) {
            self.travelled += 6;
            return;
        }

        // otherwise we step until we reach the target
        while (self.current != to) {
            self.step();
        }
    }

    pub fn travel(self: *Robot, program: []const Waypoint) void {
        // interpret the program
        for (program) |instruction| {
            self.move(instruction);
        }
    }

    pub fn travelGreedy(self: *Robot, program: *Program) void {
        // select and execute instructions

        while (program.takeBest(self.current)) |waypoint| {
            self.move(waypoint);
        }
    }
};

pub fn part1(allocator: Allocator, input: []const u8) !i64 {
    const trimmed = aoc.trim(input);
    const program = try allocator.alloc(Waypoint, trimmed.len);

    for (trimmed, 0..) |char, i| {
        program[i] = try Waypoint.fromChar(char);
    }

    var robot: Robot = .{};
    robot.travel(program);
    return robot.travelled;
}

pub fn part2(allocator: Allocator, input: []const u8) !i64 {
    _ = allocator;
    var program = try Program.init(aoc.trim(input));
    var robot: Robot = .{};

    robot.travelGreedy(&program);

    return robot.travelled;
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
