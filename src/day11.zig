const std = @import("std");
const aoc = @import("aoc.zig");
const Allocator = std.mem.Allocator;
const target = 2026;

const Instruction = struct {
    op: enum { add, reflect },
    operand: i64,
    condition: enum { always, less, greater } = .always,
    limit: i64 = 0,

    fn parse(line: []const u8) !Instruction {
        if (!std.mem.startsWith(u8, line, "acc = ")) return error.InvalidInstruction;
        var expr = line["acc = ".len..];
        var inst: Instruction = .{ .op = undefined, .operand = undefined };
        if (std.mem.find(u8, expr, " if acc ")) |i| {
            const condition = expr[i + " if acc ".len ..];
            if (condition.len < 3 or condition[1] != ' ') return error.InvalidCondition;
            inst.limit = try aoc.int(i64, condition[2..]);
            inst.condition = switch (condition[0]) {
                '<' => .less,
                '>' => .greater,
                else => return error.InvalidCondition,
            };
            expr = expr[0..i];
        }
        if (std.mem.startsWith(u8, expr, "acc + ")) {
            inst.op = .add;
            inst.operand = try aoc.int(i64, expr["acc + ".len..]);
        } else if (std.mem.endsWith(u8, expr, " - acc")) {
            inst.op = .reflect;
            inst.operand = try aoc.int(i64, expr[0 .. expr.len - " - acc".len]);
        } else return error.InvalidInstruction;
        return inst;
    }

    fn applies(inst: Instruction, acc: i128) bool {
        return switch (inst.condition) {
            .always => true,
            .less => acc < inst.limit,
            .greater => acc > inst.limit,
        };
    }
};

pub fn part1(_: Allocator, input: []const u8) !i64 {
    var acc: i64 = target;
    var lines = aoc.lines(input);
    while (lines.next()) |line| {
        if (line.len == 0) continue;
        const inst = try Instruction.parse(line);
        if (!inst.applies(acc)) continue;
        acc = switch (inst.op) {
            .add => try std.math.add(i64, acc, inst.operand),
            .reflect => try std.math.sub(i64, inst.operand, acc),
        };
    }
    return acc;
}

const Jump = struct {
    at: i128,
    delta: i128,

    fn moved(jump: Jump, inst: Instruction) Jump {
        return switch (inst.op) {
            .add => .{ .at = jump.at + inst.operand, .delta = jump.delta },
            .reflect => .{ .at = inst.operand - jump.at + 1, .delta = -jump.delta },
        };
    }
};

pub fn part2(allocator: Allocator, input: []const u8) !i128 {
    var jumps: std.ArrayList(Jump) = .empty;
    defer jumps.deinit(allocator);
    var left_tail: i128 = 1;
    var right_tail: i128 = 1;
    var lines = aoc.lines(input);
    while (lines.next()) |line| {
        if (line.len == 0) continue;
        const inst = try Instruction.parse(line);
        const cut = @as(i128, inst.limit) + @intFromBool(inst.condition == .greater);
        var below = left_tail;
        for (jumps.items) |*jump| {
            if (jump.at < cut) below += jump.delta;
            if (inst.applies(jump.at)) jump.* = jump.moved(inst);
        }
        if (inst.condition != .always and below != 0) {
            const delta = if (inst.condition == .less) below else -below;
            const edge: Jump = .{ .at = cut, .delta = -delta };
            try jumps.appendSlice(allocator, &.{ .{ .at = cut, .delta = delta }, edge.moved(inst) });
        }
        if (inst.op == .reflect) {
            switch (inst.condition) {
                .always => std.mem.swap(i128, &left_tail, &right_tail),
                .less => {
                    right_tail += left_tail;
                    left_tail = 0;
                },
                .greater => {
                    left_tail += right_tail;
                    right_tail = 0;
                },
            }
        }
    }
    var count = left_tail;
    for (jumps.items) |jump| {
        if (jump.at <= target) count += jump.delta;
    }
    return count;
}

pub fn main(init: std.process.Init) !void {
    try aoc.run(init, part1, part2);
}

test "both parts example" {
    const sample =
        \\acc = acc + 48 if acc < 460
        \\acc = 1538 - acc
        \\acc = 2109 - acc if acc > 1055
        \\acc = acc + 513
        \\acc = acc + -8 if acc > 1554
        \\acc = 3937 - acc
        \\acc = 4773 - acc if acc > 2385
        \\acc = acc + 1 if acc > 2380
        \\acc = 4765 - acc if acc < 2382
        \\acc = acc + -1 if acc < 2384
        \\acc = 4769 - acc if acc < 2385
        \\acc = acc + -359
    ;
    try std.testing.expectEqual(3545, try part1(std.testing.allocator, sample));
    try std.testing.expectEqual(40, try part2(std.testing.allocator, sample));
}

test "strict comparisons use the current accumulator" {
    const program =
        \\acc = acc + -5000000000
        \\acc = 0 - acc if acc < -4999997974
        \\acc = acc + 9 if acc > -4999997974
        \\acc = -5000000000 - acc if acc < 0
    ;
    try std.testing.expectEqual(-2026, try part1(std.testing.allocator, program));
}

test "negative locations and strict boundary conditions" {
    const alloc = std.testing.allocator;
    try std.testing.expectEqual(2, try part2(alloc, "acc = acc + 3000 if acc < 2026"));
    try std.testing.expectEqual(0, try part2(alloc, "acc = acc + 1 if acc > 2025"));
    try std.testing.expectEqual(2, try part2(alloc, "acc = 4053 - acc if acc > 2026"));
    try std.testing.expectEqual(1, try part2(alloc, "acc = 4052 - acc if acc < 2026"));
    try std.testing.expectEqual(0, try part2(alloc, "acc = 4051 - acc if acc > 2025"));
}

test "locations outside the signed 64-bit range" {
    const program = "acc = acc + -9223372036854775808 if acc > 9223372036854775807";
    try std.testing.expectEqual(2, try part2(std.testing.allocator, program));
}
