const std = @import("std");
const aoc = @import("aoc.zig");
const Allocator = std.mem.Allocator;
const BigInt = std.math.big.int.Managed;

const Coordinates = struct {
    x: i64,
    y: i64,
};

const Position = struct {
    x: Dyadic,
    y: Dyadic,

    fn init(allocator: Allocator, literal: Coordinates) !Position {
        var x = try Dyadic.fromInt(allocator, literal.x);
        errdefer x.deinit();
        return .{ .x = x, .y = try Dyadic.fromInt(allocator, literal.y) };
    }

    fn deinit(self: *Position) void {
        self.x.deinit();
        self.y.deinit();
    }

    fn subtractScaled(
        self: *Position,
        allocator: Allocator,
        other: *const Position,
        coefficient: i8,
    ) !void {
        var x = try self.x.addScaled(allocator, &other.x, -coefficient);
        errdefer x.deinit();
        const y = try self.y.addScaled(allocator, &other.y, -coefficient);

        self.deinit();
        self.* = .{ .x = x, .y = y };
    }

    fn divide(self: *Position, coefficient: i8) !void {
        std.debug.assert(coefficient == -2 or coefficient == -1 or
            coefficient == 1 or coefficient == 2);
        if (coefficient < 0) {
            self.x.negate();
            self.y.negate();
        }
        if (coefficient == -2 or coefficient == 2) {
            try self.x.half();
            try self.y.half();
        }
    }

    fn isZero(self: *const Position) bool {
        return self.x.numerator.eqlZero() and self.y.numerator.eqlZero();
    }

    fn toText(self: *const Position, allocator: Allocator) ![]u8 {
        const x = try self.x.toDecimal(allocator);
        defer allocator.free(x);
        const y = try self.y.toDecimal(allocator);
        defer allocator.free(y);
        return std.fmt.allocPrint(allocator, "{s},{s}", .{ x, y });
    }
};

const Term = struct {
    node: usize,
    coefficient: i8,
};

const Constraint = struct {
    terms: [3]Term = undefined,
    len: usize = 0,
    constant: Coordinates = .{ .x = 0, .y = 0 },

    fn addTerm(self: *Constraint, node: usize, coefficient: i8) void {
        for (self.terms[0..self.len], 0..) |*term, i| {
            if (term.node != node) continue;
            term.coefficient += coefficient;
            if (term.coefficient == 0) {
                self.len -= 1;
                self.terms[i] = self.terms[self.len];
            }
            return;
        }
        std.debug.assert(self.len < self.terms.len);
        self.terms[self.len] = .{ .node = node, .coefficient = coefficient };
        self.len += 1;
    }

    fn evaluate(
        self: *const Constraint,
        allocator: Allocator,
        nodes: []const Node,
    ) !?Assignment {
        var unknown: ?Term = null;
        for (self.terms[0..self.len]) |term| {
            if (nodes[term.node].value == null) {
                if (unknown != null) return null;
                unknown = term;
            }
        }

        var remainder = try Position.init(allocator, self.constant);
        errdefer remainder.deinit();
        for (self.terms[0..self.len]) |term| {
            if (nodes[term.node].value) |*value| {
                try remainder.subtractScaled(allocator, value, term.coefficient);
            }
        }

        if (unknown) |term| {
            try remainder.divide(term.coefficient);
            return .{ .node = term.node, .value = remainder };
        }

        if (!remainder.isZero()) return error.ConflictingDefinition;
        remainder.deinit();
        return null;
    }
};

const Node = struct {
    constraints: std.ArrayList(usize) = .empty,
    value: ?Position = null,
};

const Assignment = struct {
    node: usize,
    value: Position,
};

const Document = struct {
    nodes: std.ArrayList(Node) = .empty,
    names: std.StringHashMapUnmanaged(usize) = .empty,
    constraints: std.ArrayList(Constraint) = .empty,

    fn deinit(self: *Document, allocator: Allocator) void {
        for (self.nodes.items) |*node| {
            if (node.value) |*value| value.deinit();
            node.constraints.deinit(allocator);
        }
        self.nodes.deinit(allocator);
        self.names.deinit(allocator);
        self.constraints.deinit(allocator);
    }

    fn getOrAdd(self: *Document, allocator: Allocator, name: []const u8) !usize {
        if (name.len == 0) return error.InvalidName;
        for (name) |char| {
            if (char < 'A' or char > 'Z') return error.InvalidName;
        }

        if (self.names.get(name)) |index| return index;
        const index = self.nodes.items.len;

        try self.nodes.append(allocator, .{});
        errdefer _ = self.nodes.pop();
        try self.names.put(allocator, name, index);
        return index;
    }

    fn parse(allocator: Allocator, input: []const u8) !Document {
        var document: Document = .{};
        errdefer document.deinit(allocator);

        var lines = aoc.lines(input);
        while (lines.next()) |line| {
            var words = aoc.words(line);
            const name = words.next() orelse continue;
            const index = try document.getOrAdd(allocator, name);

            try requireWord(&words, "is");
            const kind = words.next() orelse return error.InvalidInstruction;

            var constraint: Constraint = .{};
            if (std.mem.eql(u8, kind, "at")) {
                const text = words.next() orelse return error.InvalidInstruction;
                constraint.constant = try parseCoordinates(text);
                constraint.addTerm(index, 1);
            } else if (std.mem.eql(u8, kind, "between")) {
                const left = words.next() orelse return error.InvalidInstruction;
                try requireWord(&words, "and");
                const right = words.next() orelse return error.InvalidInstruction;

                constraint.addTerm(index, 2);
                constraint.addTerm(try document.getOrAdd(allocator, left), -1);
                constraint.addTerm(try document.getOrAdd(allocator, right), -1);
            } else {
                constraint.constant = try parseCoordinates(kind);
                try requireWord(&words, "from");
                const base = words.next() orelse return error.InvalidInstruction;

                constraint.addTerm(index, 1);
                constraint.addTerm(try document.getOrAdd(allocator, base), -1);
            }

            if (words.next() != null) return error.InvalidInstruction;
            const constraint_id = document.constraints.items.len;
            try document.constraints.append(allocator, constraint);
            for (constraint.terms[0..constraint.len]) |term| {
                try document.nodes.items[term.node].constraints.append(allocator, constraint_id);
            }
            if (constraint.len == 0) {
                try document.nodes.items[index].constraints.append(allocator, constraint_id);
            }
        }

        return document;
    }

    fn resolve(self: *Document, allocator: Allocator, name: []const u8) !*const Position {
        const root = self.names.get(name) orelse return error.UndefinedLocation;

        const active_nodes = try allocator.alloc(bool, self.nodes.items.len);
        defer allocator.free(active_nodes);
        @memset(active_nodes, false);
        const active_constraints = try allocator.alloc(bool, self.constraints.items.len);
        defer allocator.free(active_constraints);
        @memset(active_constraints, false);

        var component: std.ArrayList(usize) = .empty;
        defer component.deinit(allocator);
        var queue: std.ArrayList(usize) = .empty;
        defer queue.deinit(allocator);

        active_nodes[root] = true;
        try component.append(allocator, root);
        var cursor: usize = 0;
        while (cursor < component.items.len) : (cursor += 1) {
            for (self.nodes.items[component.items[cursor]].constraints.items) |id| {
                if (active_constraints[id]) continue;
                active_constraints[id] = true;
                try queue.append(allocator, id);

                const constraint = &self.constraints.items[id];
                for (constraint.terms[0..constraint.len]) |term| {
                    if (active_nodes[term.node]) continue;
                    active_nodes[term.node] = true;
                    try component.append(allocator, term.node);
                }
            }
        }

        cursor = 0;
        while (cursor < queue.items.len) : (cursor += 1) {
            const constraint = &self.constraints.items[queue.items[cursor]];
            if (try constraint.evaluate(allocator, self.nodes.items)) |assignment| {
                const node = &self.nodes.items[assignment.node];
                node.value = assignment.value;
                for (node.constraints.items) |id| {
                    if (active_constraints[id]) try queue.append(allocator, id);
                }
            }
        }

        if (self.nodes.items[root].value == null) return error.PropagationStalled;
        return &self.nodes.items[root].value.?;
    }

    fn resolveLinear(
        self: *Document,
        allocator: Allocator,
        name: []const u8,
    ) ![]const u8 {
        const root = self.names.get(name) orelse
            return error.UndefinedLocation;

        const n = self.nodes.items.len;

        const columns = try allocator.alloc(?usize, n);
        defer allocator.free(columns);
        @memset(columns, null);

        const visited = try allocator.alloc(
            bool,
            self.constraints.items.len,
        );
        defer allocator.free(visited);
        @memset(visited, false);

        var nodes: std.ArrayList(usize) = .empty;
        defer nodes.deinit(allocator);

        var equations: std.ArrayList(usize) = .empty;
        defer equations.deinit(allocator);

        columns[root] = 0;
        try nodes.append(allocator, root);

        var cursor: usize = 0;
        while (cursor < nodes.items.len) : (cursor += 1) {
            const node = nodes.items[cursor];

            for (self.nodes.items[node].constraints.items) |id| {
                if (visited[id]) continue;
                visited[id] = true;

                try equations.append(allocator, id);

                const constraint = self.constraints.items[id];

                for (constraint.terms[0..constraint.len]) |term| {
                    if (columns[term.node] != null) continue;

                    columns[term.node] = nodes.items.len;
                    try nodes.append(allocator, term.node);
                }
            }
        }

        const variables = nodes.items.len;
        const rows = equations.items.len;
        const width = variables + 2;

        const matrix = try allocator.alloc(
            i128,
            try std.math.mul(usize, rows, width),
        );
        defer allocator.free(matrix);
        @memset(matrix, 0);

        for (equations.items, 0..) |id, i| {
            const constraint = self.constraints.items[id];
            const row = matrix[i * width ..][0..width];

            for (constraint.terms[0..constraint.len]) |term| {
                row[columns[term.node].?] = term.coefficient;
            }

            row[variables] = constraint.constant.x;
            row[variables + 1] = constraint.constant.y;
        }

        var rank: usize = 0;

        for (1..variables) |column| {
            if (rank == rows) break;

            var pivot: ?usize = null;

            for (rank..rows) |i| {
                const value = matrix[i * width + column];
                if (value == 0) continue;

                if (pivot == null or
                    @abs(value) <
                        @abs(matrix[pivot.? * width + column]))
                {
                    pivot = i;
                }
            }

            const p = pivot orelse continue;

            if (p != rank) {
                for (0..width) |j| {
                    std.mem.swap(
                        i128,
                        &matrix[p * width + j],
                        &matrix[rank * width + j],
                    );
                }
            }

            const pivot_row = matrix[rank * width ..][0..width];

            for (rank + 1..rows) |i| {
                const row = matrix[i * width ..][0..width];

                if (row[column] == 0) continue;

                try eliminateRow(row, pivot_row, column);
            }

            rank += 1;
        }

        var result: ?struct {
            coefficient: i128,
            x: i128,
            y: i128,
        } = null;

        for (rank..rows) |i| {
            const row = matrix[i * width ..][0..width];

            const coefficient = row[0];
            const x = row[variables];
            const y = row[variables + 1];

            if (coefficient == 0) {
                if (x != 0 or y != 0)
                    return error.ConflictingDefinition;

                continue;
            }

            if (result) |previous| {
                if (try std.math.mul(i128, previous.x, coefficient) !=
                    try std.math.mul(i128, x, previous.coefficient))
                    return error.ConflictingDefinition;

                if (try std.math.mul(i128, previous.y, coefficient) !=
                    try std.math.mul(i128, y, previous.coefficient))
                    return error.ConflictingDefinition;
            } else {
                result = .{
                    .coefficient = coefficient,
                    .x = x,
                    .y = y,
                };
            }
        }

        const answer = result orelse
            return error.UnderdeterminedLocation;

        if (@rem(answer.x, answer.coefficient) != 0 or
            @rem(answer.y, answer.coefficient) != 0)
            return error.NonIntegralCoordinates;

        return std.fmt.allocPrint(
            allocator,
            "{d},{d}",
            .{
                @divExact(answer.x, answer.coefficient),
                @divExact(answer.y, answer.coefficient),
            },
        );
    }
};

fn gcd(a: u128, b: u128) u128 {
    var x = a;
    var y = b;

    while (y != 0) {
        const r = x % y;
        x = y;
        y = r;
    }

    return x;
}

fn normalizeRow(row: []i128) !void {
    var divisor: u128 = 0;

    for (row) |value| {
        divisor = gcd(divisor, @abs(value));
        if (divisor == 1) return;
    }

    if (divisor <= 1) return;

    const d = std.math.cast(i128, divisor) orelse
        return error.Overflow;

    for (row) |*value| {
        value.* = @divExact(value.*, d);
    }
}

fn eliminateRow(
    row: []i128,
    pivot: []const i128,
    column: usize,
) !void {
    const a = pivot[column];
    const b = row[column];

    const d = std.math.cast(
        i128,
        gcd(@abs(a), @abs(b)),
    ) orelse return error.Overflow;

    const left = @divExact(a, d);
    const right = @divExact(b, d);

    for (row, pivot) |*value, p| {
        const lhs = try std.math.mul(i128, left, value.*);
        const rhs = try std.math.mul(i128, right, p);

        value.* = try std.math.sub(i128, lhs, rhs);
    }

    try normalizeRow(row);
}

fn requireWord(words: anytype, expected: []const u8) !void {
    const word = words.next() orelse return error.InvalidInstruction;
    if (!std.mem.eql(u8, word, expected)) return error.InvalidInstruction;
}

fn parseCoordinates(text: []const u8) !Coordinates {
    var parts = aoc.split(text, ',');
    const x = parts.next().?;
    const y = parts.next() orelse return error.InvalidCoordinates;
    if (parts.next() != null) return error.InvalidCoordinates;

    return .{
        .x = try aoc.int(i64, x),
        .y = try aoc.int(i64, y),
    };
}

pub fn part1(allocator: Allocator, input: []const u8) ![]const u8 {
    var document = try Document.parse(allocator, input);
    defer document.deinit(allocator);

    const shovel = try document.resolve(allocator, "SHOVEL");
    return shovel.toText(allocator);
}

pub fn part2(allocator: Allocator, input: []const u8) ![]const u8 {
    var document = try Document.parse(allocator, input);
    defer document.deinit(allocator);

    return document.resolveLinear(allocator, "X");
}

pub fn main(init: std.process.Init) !void {
    try aoc.run(init, part1, part2);
}

fn expectAnswer(expected: []const u8, input: []const u8) !void {
    const answer = try part1(std.testing.allocator, input);
    defer std.testing.allocator.free(answer);
    try std.testing.expectEqualStrings(expected, answer);
}

test "part 1 example ignores the undefined H" {
    const sample =
        \\A is at 10606,13707
        \\B is +17,-161 from A
        \\C is -91,+60 from D
        \\E is at 10379,13888
        \\G is +0,-0 from H
        \\SHOVEL is between F and C
        \\F is at 9960,13817
        \\D is between E and B
    ;
    try expectAnswer("10185,13797", sample);
}

test "unrelated cycles and missing definitions are harmless" {
    const input =
        \\X is +1,+0 from Y
        \\Y is +1,+0 from X
        \\Z is between MISSING and ABSENT
        \\SHOVEL is at 12,-3
    ;
    try expectAnswer("12,-3", input);
}

test "shared dependencies and repeated operands are not cycles" {
    const input =
        \\SHOVEL is between C and D
        \\C is between B and B
        \\D is +2,+0 from B
        \\B is +1,-1 from A
        \\A is at 0,0
    ;
    try expectAnswer("2,-1", input);
}

test "fractional intermediates can produce integer coordinates" {
    const input =
        \\A is at 0,0
        \\B is at 1,1
        \\C is between A and B
        \\D is at 2,2
        \\E is between B and D
        \\SHOVEL is between C and E
    ;
    try expectAnswer("1,1", input);
}

test "negative fractional coordinates and CRLF input" {
    try expectAnswer("-0.5,-1.5", "\r\n A is at -1,-3\r\nB is at +0,-0\r\nSHOVEL is between A and B\r\n");
}

test "missing target and unresolved constraints are reported" {
    try std.testing.expectError(error.UndefinedLocation, part1(std.testing.allocator, "A is at 0,0"));
    try std.testing.expectError(error.PropagationStalled, part1(std.testing.allocator, "SHOVEL is +0,+0 from MISSING"));
    try std.testing.expectError(error.PropagationStalled, part1(std.testing.allocator, "SHOVEL is +1,+0 from A\nA is +0,+0 from SHOVEL"));
}

test "repeated definitions are retained and checked" {
    const input =
        \\A is between B and C
        \\A is at 6,10
        \\B is at 4,8
        \\C is at 8,12
        \\A is at 6,10
        \\SHOVEL is +2,+3 from A
    ;
    try expectAnswer("8,13", input);
}

test "an alternative definition anchors a cycle" {
    const input =
        \\A is +0,+0 from LOOP
        \\LOOP is +0,+0 from A
        \\A is at 6,10
        \\SHOVEL is +2,+3 from A
    ;
    try expectAnswer("8,13", input);
}

test "inverse offset and midpoint deductions" {
    try expectAnswer("7,16", "A is at 10,20\nA is +3,+4 from SHOVEL");
    try expectAnswer("5,9", "M is at 3,5\nM is between A and SHOVEL\nA is at 1,1");
}

test "repeated variables are combined before counting unknowns" {
    try expectAnswer("4,6", "SHOVEL is between SHOVEL and A\nA is at 4,6");
    try expectAnswer("4,6", "SHOVEL is between A and A\nA is at 4,6");
}

test "contradictory reachable definitions are errors" {
    try std.testing.expectError(error.ConflictingDefinition, part1(
        std.testing.allocator,
        "SHOVEL is at 0,0\nSHOVEL is at 1,1",
    ));
    try std.testing.expectError(error.ConflictingDefinition, part1(
        std.testing.allocator,
        "SHOVEL is +1,+0 from SHOVEL",
    ));
    try expectAnswer("1,2", "SHOVEL is +0,+0 from SHOVEL\nSHOVEL is at 1,2");
}

test "unrelated repeated definitions do not block the target" {
    try expectAnswer("12,34", "A is at 0,0\nA is at 1,1\nSHOVEL is at 12,34");
}

test "propagation does not pretend to solve every linear system" {
    const input =
        \\ZERO is at 0,0
        \\ONE is at 1,1
        \\SHOVEL is between B and ZERO
        \\B is between SHOVEL and ONE
    ;
    try std.testing.expectError(error.PropagationStalled, part1(std.testing.allocator, input));
}

test "malformed instructions are rejected" {
    try std.testing.expectError(error.InvalidInstruction, part1(std.testing.allocator, "SHOVEL is between A or B"));
    try std.testing.expectError(error.InvalidCoordinates, part1(std.testing.allocator, "SHOVEL is at 1,2,3"));
}

fn documentAllocationFailureCase(allocator: Allocator) !void {
    const input =
        \\A is +3,+4 from SHOVEL
        \\A is between B and C
        \\B is at 1,3
        \\C is at 3,5
        \\A is at 2,4
    ;
    const answer = try part1(allocator, input);
    defer allocator.free(answer);
    try std.testing.expectEqualStrings("-1,0", answer);
}

test "document allocation failures release owned memory" {
    try std.testing.checkAllAllocationFailures(
        std.testing.allocator,
        documentAllocationFailureCase,
        .{},
    );
}

test {
    _ = aoc;
}

pub const Dyadic = struct {
    numerator: BigInt,
    exponent: usize = 0,

    pub fn fromInt(allocator: Allocator, value: i64) !Dyadic {
        return .{ .numerator = try BigInt.initSet(allocator, value) };
    }

    pub fn deinit(self: *Dyadic) void {
        self.numerator.deinit();
        self.* = undefined;
    }

    fn normalize(self: *Dyadic) !void {
        if (self.numerator.eqlZero()) {
            self.numerator.setSign(true);
            self.exponent = 0;
            return;
        }

        const common = self.numerator.toConst().ctz(self.exponent);
        if (common == 0) return;
        try self.numerator.shiftRight(&self.numerator, common);
        self.exponent -= common;
    }

    pub fn add(
        self: *const Dyadic,
        allocator: Allocator,
        other: *const Dyadic,
    ) !Dyadic {
        var result: Dyadic = .{
            .numerator = try self.numerator.cloneWithDifferentAllocator(allocator),
            .exponent = @max(self.exponent, other.exponent),
        };
        errdefer result.deinit();

        var right = try other.numerator.cloneWithDifferentAllocator(allocator);
        defer right.deinit();

        try result.numerator.shiftLeft(
            &result.numerator,
            result.exponent - self.exponent,
        );
        try right.shiftLeft(&right, result.exponent - other.exponent);
        try result.numerator.add(&result.numerator, &right);
        try result.normalize();
        return result;
    }

    pub fn addInt(self: *const Dyadic, allocator: Allocator, delta: i64) !Dyadic {
        var integer = try Dyadic.fromInt(allocator, delta);
        defer integer.deinit();
        return self.add(allocator, &integer);
    }

    pub fn negate(self: *Dyadic) void {
        if (!self.numerator.eqlZero())
            self.numerator.setSign(!self.numerator.isPositive());
    }

    fn double(self: *Dyadic) !void {
        if (self.exponent != 0) {
            self.exponent -= 1;
        } else {
            try self.numerator.shiftLeft(&self.numerator, 1);
        }
    }

    pub fn addScaled(
        self: *const Dyadic,
        allocator: Allocator,
        other: *const Dyadic,
        coefficient: i8,
    ) !Dyadic {
        std.debug.assert(coefficient == -2 or coefficient == -1 or
            coefficient == 1 or coefficient == 2);
        var term: Dyadic = .{
            .numerator = try other.numerator.cloneWithDifferentAllocator(allocator),
            .exponent = other.exponent,
        };
        defer term.deinit();
        if (coefficient < 0) term.negate();
        if (coefficient == -2 or coefficient == 2) try term.double();
        return self.add(allocator, &term);
    }

    pub fn half(self: *Dyadic) !void {
        if (self.numerator.eqlZero()) return;

        if (self.numerator.toConst().ctz(1) != 0) {
            try self.numerator.shiftRight(&self.numerator, 1);
        } else {
            self.exponent = try std.math.add(usize, self.exponent, 1);
        }
    }

    pub fn toDecimal(self: *const Dyadic, allocator: Allocator) ![]u8 {
        if (self.exponent == 0)
            return self.numerator.toString(allocator, 10, .lower);

        var scaled = try self.numerator.cloneWithDifferentAllocator(allocator);
        defer scaled.deinit();
        const negative = !scaled.isPositive();
        scaled.setSign(true);

        var five = try BigInt.initSet(allocator, 5);
        defer five.deinit();
        for (0..self.exponent) |_| {
            try scaled.mul(&scaled, &five);
        }

        const digits = try scaled.toString(allocator, 10, .lower);
        defer allocator.free(digits);

        const sign_len: usize = if (negative) 1 else 0;
        const integer_len = if (digits.len > self.exponent)
            digits.len - self.exponent
        else
            1;

        const point = try std.math.add(usize, sign_len, integer_len);
        const fraction_start = try std.math.add(usize, point, 1);
        const length = try std.math.add(usize, fraction_start, self.exponent);
        const output = try allocator.alloc(u8, length);

        @memset(output, '0');
        if (negative) output[0] = '-';
        output[point] = '.';

        if (digits.len > self.exponent) {
            @memcpy(output[sign_len..point], digits[0..integer_len]);
            @memcpy(output[fraction_start..], digits[integer_len..]);
        } else {
            @memcpy(output[output.len - digits.len ..], digits);
        }

        return output;
    }
};

fn expectDecimal(expected: []const u8, value: *const Dyadic) !void {
    const text = try value.toDecimal(std.testing.allocator);
    defer std.testing.allocator.free(text);
    try std.testing.expectEqualStrings(expected, text);
}

test "exact halves and canonical integers" {
    var value = try Dyadic.fromInt(std.testing.allocator, 6);
    defer value.deinit();
    try value.half();
    try expectDecimal("3", &value);
    try value.half();
    try expectDecimal("1.5", &value);
    try value.half();
    try expectDecimal("0.75", &value);
}

test "negative values including negative fractions close to zero" {
    var value = try Dyadic.fromInt(std.testing.allocator, -3);
    defer value.deinit();
    try value.half();
    try expectDecimal("-1.5", &value);
    try value.half();
    try value.half();
    try expectDecimal("-0.375", &value);

    var zero = try Dyadic.fromInt(std.testing.allocator, 0);
    defer zero.deinit();
    try zero.half();
    try expectDecimal("0", &zero);
    try std.testing.expectEqual(@as(usize, 0), zero.exponent);
}

test "different denominator exponents and integer offsets" {
    var left = try Dyadic.fromInt(std.testing.allocator, 1);
    defer left.deinit();
    try left.half();

    var right = try Dyadic.fromInt(std.testing.allocator, 1);
    defer right.deinit();
    for (0..3) |_| try right.half();

    var sum = try left.add(std.testing.allocator, &right);
    defer sum.deinit();
    try expectDecimal("0.625", &sum);
    try expectDecimal("0.5", &left);
    try expectDecimal("0.125", &right);

    var shifted = try sum.addInt(std.testing.allocator, -1);
    defer shifted.deinit();
    try expectDecimal("-0.375", &shifted);
}

test "fractional intermediates can cancel to an integer" {
    var left = try Dyadic.fromInt(std.testing.allocator, 1);
    defer left.deinit();
    try left.half();

    var right = try Dyadic.fromInt(std.testing.allocator, 3);
    defer right.deinit();
    try right.half();

    var midpoint = try left.add(std.testing.allocator, &right);
    defer midpoint.deinit();
    try midpoint.half();
    try expectDecimal("1", &midpoint);
    try std.testing.expectEqual(@as(usize, 0), midpoint.exponent);

    var zero = try midpoint.addInt(std.testing.allocator, -1);
    defer zero.deinit();
    try expectDecimal("0", &zero);
    try std.testing.expectEqual(@as(usize, 0), zero.exponent);
}

test "more than 128 halvings retain exact precision" {
    var value = try Dyadic.fromInt(std.testing.allocator, 1);
    defer value.deinit();
    for (0..200) |_| try value.half();
    try std.testing.expectEqual(@as(usize, 200), value.exponent);
    const text = try value.toDecimal(std.testing.allocator);
    defer std.testing.allocator.free(text);
    try std.testing.expectEqual(@as(usize, 202), text.len);
    try std.testing.expectEqualStrings(
        "0.00000000000000000000000000000000000000000000000000000000000062230152778611417071440640537801242405902521687211671331011166147896988340353834411839448231257136169569665895551224821247160434722900390625",
        text,
    );
}

test "values can exceed the parsed integer range" {
    var left = try Dyadic.fromInt(std.testing.allocator, std.math.maxInt(i64));
    defer left.deinit();
    var sum = try left.add(std.testing.allocator, &left);
    defer sum.deinit();
    try expectDecimal("18446744073709551614", &sum);
}

fn allocationFailureCase(allocator: Allocator) !void {
    var left = try Dyadic.fromInt(allocator, -3);
    defer left.deinit();
    try left.half();

    var right = try Dyadic.fromInt(allocator, 1);
    defer right.deinit();
    for (0..3) |_| try right.half();

    var sum = try left.add(allocator, &right);
    defer sum.deinit();
    var shifted = try sum.addInt(allocator, 1);
    defer shifted.deinit();
    const text = try shifted.toDecimal(allocator);
    defer allocator.free(text);
    try std.testing.expectEqualStrings("-0.375", text);
}

test "all arithmetic allocation failure paths clean up" {
    try std.testing.checkAllAllocationFailures(
        std.testing.allocator,
        allocationFailureCase,
        .{},
    );
}
