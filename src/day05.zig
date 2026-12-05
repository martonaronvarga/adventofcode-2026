const std = @import("std");
const aoc = @import("aoc.zig");
const Allocator = std.mem.Allocator;
// The screen initially displays the value 0. The available buttons (your
// puzzle input) might be any of the following, where A and B are placeholders
// for numbers:

// [A]: When pressed, appends A to the displayed value. (If the displayed value
// was 0, it is replaced with A instead.) So, if the screen currently shows 0,
// pushing [3] once would change the value to 3, and pushing it a second time would
// change the value to 33.
// [*A]: When pressed, multiplies the displayed value by A. If the screen
// currently shows 0, pushing [*11] once would leave the value as 0; if the screen
// currently shows 123, pushing [*11] would change the value to 1353.
// [/A]: When pressed, divides the displayed value by A, rounded down. If the
// screen currently shows 118, pushing [/7] would change the value to 16; pushing
// [/7] again would change the value to 2.
// [A->B]: When pressed, replaces all instances of A in the displayed value
// with B. If the screen currently shows 101, pushing [1->8] would change the value
// to 808. If the screen currently shows 0, pushing [0->8] would change the value
// to 8.
// [oct]: When pressed, replaces the displayed value with the digits of its
// octal representation. If the screen currently shows 123, pushing [oct] would
// change the value to 173; pushing [oct] a second time would change the value
// to 255.
// [bksp]: When pressed, removes the rightmost digit of the displayed value.
// (If the displayed value only had one digit, the value becomes 0 instead.) If the
// screen currently shows 26, pushing [bksp] would change the value to 2; pushing
// [bksp] a second time would change the value to 0, and pushing [bksp] again would
// leave the value as 0.

const Button = union(enum) {
    append: u8,
    multiply: u64,
    divide: u64,
    replace: struct { from: u8, to: u8 },
    octal,
    backspace,

    pub fn apply(self: Button, value: u64) u128 {
        const x: u128 = value;

        return switch (self) {
            .append => |digit| x * 10 + digit,
            .multiply => |factor| x * factor,
            .divide => |divisor| x / divisor,
            .replace => |r| replaceDigits(value, r.from, r.to),
            .octal => toOctal(value),
            .backspace => x / 10,
        };
    }

    pub fn parse(token: []const u8) !Button {
        if (token.len < 3) return error.InvalidButton;

        if (token[0] != '[' or token[token.len - 1] != ']')
            return error.InvalidButton;

        const body = token[1 .. token.len - 1];

        if (std.mem.eql(u8, body, "oct"))
            return .octal;

        if (std.mem.eql(u8, body, "bksp"))
            return .backspace;

        if (body[0] == '*') {
            return .{
                .multiply = try aoc.int(u64, body[1..]),
            };
        }

        if (body[0] == '/') {
            const divisor = try aoc.int(u64, body[1..]);

            if (divisor == 0) return error.DivisionByZero;

            return .{ .divide = divisor };
        }

        if (body.len == 4 and
            body[1] == '-' and body[2] == '>')
        {
            return .{
                .replace = .{
                    .from = try parseDigit(body[0]),
                    .to = try parseDigit(body[3]),
                },
            };
        }

        if (body.len == 1) {
            return .{
                .append = try parseDigit(body[0]),
            };
        }

        return error.InvalidButton;
    }
};

fn parseDigit(char: u8) !u8 {
    if (char < '0' or char > '9')
        return error.InvalidDigit;

    return char - '0';
}

fn replaceDigits(value: u64, from: u8, to: u8) u128 {
    if (value == 0) {
        return if (from == 0) to else 0;
    }

    var remaining = value;
    var result: u128 = 0;
    var place: u128 = 1;

    while (remaining > 0) {
        const digit = remaining % 10;
        const replacement = if (digit == from) to else digit;

        result += replacement * place;

        remaining /= 10;
        place *= 10;
    }

    return result;
}

fn toOctal(value: u64) u128 {
    var remaining = value;
    var result: u128 = 0;
    var place: u128 = 1;

    while (remaining > 0) {
        result += (remaining % 8) * place;

        remaining /= 8;
        place *= 10;
    }

    return result;
}

fn parseButtons(
    allocator: Allocator,
    input: []const u8,
) ![]Button {
    var buttons: std.ArrayList(Button) = .empty;
    errdefer buttons.deinit(allocator);

    var tokens = aoc.words(input);

    while (tokens.next()) |token| {
        try buttons.append(
            allocator,
            try Button.parse(token),
        );
    }

    return buttons.toOwnedSlice(allocator);
}

const Node = struct {
    value: u64,
    depth: usize,
};

const SearchOptions = struct {
    max_depth: ?usize = null,
    max_value: ?u64 = null,
};

fn search(
    allocator: Allocator,
    buttons: []const Button,
    options: SearchOptions,
) !i64 {
    var visited = std.AutoHashMap(u64, void).init(allocator);
    defer visited.deinit();

    var queue: std.ArrayList(Node) = .empty;
    defer queue.deinit(allocator);

    try visited.put(0, {});
    try queue.append(allocator, .{
        .value = 0,
        .depth = 0,
    });

    var head: usize = 0;
    var total: u128 = 0;

    while (head < queue.items.len) : (head += 1) {
        const node = queue.items[head];

        if (options.max_depth) |limit| {
            if (node.depth >= limit) continue;
        }

        for (buttons) |button| {
            const raw = button.apply(node.value);

            if (options.max_value) |limit| {
                if (raw > limit) continue;
            }

            const next = std.math.cast(u64, raw) orelse return error.Overflow;

            const entry = try visited.getOrPut(next);

            if (entry.found_existing) continue;

            entry.value_ptr.* = {};

            total += next;

            try queue.append(allocator, .{
                .value = next,
                .depth = node.depth + 1,
            });
        }
    }

    return std.math.cast(i64, total) orelse error.Overflow;
}

pub fn part1(allocator: Allocator, input: []const u8) !i64 {
    const buttons = try parseButtons(allocator, input);
    defer allocator.free(buttons);

    return search(allocator, buttons, .{
        .max_depth = 3,
    });
}

pub fn part2(allocator: Allocator, input: []const u8) !i64 {
    const buttons = try parseButtons(allocator, input);
    defer allocator.free(buttons);

    return search(allocator, buttons, .{
        .max_value = 9999,
    });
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
