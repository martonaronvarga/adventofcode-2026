const std = @import("std");

pub const Allocator = std.mem.Allocator;

/// Iterate over borrowed lines, preserving interior blank lines and stripping
/// CR in CRLF input. A terminal newline does not create an extra empty line.
pub const Lines = struct {
    rest: []const u8,

    pub fn next(self: *Lines) ?[]const u8 {
        if (self.rest.len == 0) return null;
        const end = std.mem.findScalar(u8, self.rest, '\n') orelse self.rest.len;
        var line = self.rest[0..end];
        self.rest = if (end == self.rest.len) self.rest[end..] else self.rest[end + 1 ..];
        if (line.len > 0 and line[line.len - 1] == '\r') line = line[0 .. line.len - 1];
        return line;
    }
};

pub fn lines(input: []const u8) Lines {
    return .{ .rest = input };
}

/// Split on any ASCII whitespace, ignoring empty fields.
pub fn words(input: []const u8) std.mem.TokenIterator(u8, .any) {
    return std.mem.tokenizeAny(u8, input, " \t\r\n\x0b\x0c");
}

/// Split on one delimiter, preserving empty fields (including the last one).
pub fn split(input: []const u8, delimiter: u8) std.mem.SplitIterator(u8, .scalar) {
    return std.mem.splitScalar(u8, input, delimiter);
}

pub fn trim(input: []const u8) []const u8 {
    return std.mem.trim(u8, input, " \t\r\n\x0b\x0c");
}

/// Parse a base-10 integer; malformed values and overflow are errors.
pub fn int(comptime T: type, input: []const u8) !T {
    return std.fmt.parseInt(T, trim(input), 10);
}

/// Parse delimiter-separated integers. The caller owns the returned slice.
/// Unlike tokenization, this rejects empty fields, e.g. "1,,2".
pub fn ints(comptime T: type, allocator: Allocator, input: []const u8, delimiter: u8) ![]T {
    if (trim(input).len == 0) return allocator.alloc(T, 0);
    var count: usize = 1;
    for (input) |c| {
        if (c == delimiter) count += 1;
    }
    const result = try allocator.alloc(T, count);
    errdefer allocator.free(result);
    var fields = split(input, delimiter);
    for (result) |*value| value.* = try int(T, fields.next().?);
    return result;
}

/// Parse whitespace-separated integers. The caller owns the returned slice.
pub fn wordInts(comptime T: type, allocator: Allocator, input: []const u8) ![]T {
    var tokens = words(input);
    var count: usize = 0;
    while (tokens.next() != null) count += 1;
    const result = try allocator.alloc(T, count);
    errdefer allocator.free(result);
    tokens = words(input);
    for (result) |*value| value.* = try int(T, tokens.next().?);
    return result;
}

/// Borrowed rectangular grid, backed by an allocated slice of row views.
/// The input must outlive the grid. Free rows (not the input) with deinit.
pub const Grid = struct {
    rows: [][]const u8,
    width: usize,
    height: usize,

    pub fn deinit(self: Grid, allocator: Allocator) void {
        allocator.free(self.rows);
    }

    pub fn at(self: Grid, x: usize, y: usize) u8 {
        return self.rows[y][x];
    }
};

pub fn grid(allocator: Allocator, input: []const u8) !Grid {
    var it = lines(input);
    const first = it.next() orelse return error.EmptyGrid;
    if (first.len == 0) return error.EmptyGrid;
    var height: usize = 1;
    while (it.next()) |row| {
        if (row.len != first.len) return error.RaggedGrid;
        height += 1;
    }
    const rows = try allocator.alloc([]const u8, height);
    it = lines(input);
    for (rows) |*row| row.* = it.next().?;
    return .{ .rows = rows, .width = first.len, .height = height };
}

/// Shared executable entry point. Puzzle functions receive only memory and
/// input text. Each part gets its own short-lived arena, independently of I/O.
pub fn run(init: std.process.Init, comptime part1: anytype, comptime part2: anytype) !void {
    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    if (args.len != 3) return error.ExpectedInputPathAndPart;
    const selection = args[2];
    const both = std.mem.eql(u8, selection, "both");
    const one = std.mem.eql(u8, selection, "1");
    const two = std.mem.eql(u8, selection, "2");
    if (!both and !one and !two) return error.InvalidPart;

    const input = std.Io.Dir.cwd().readFileAlloc(init.io, args[1], arena, .limited(64 * 1024 * 1024)) catch |err| {
        std.debug.print("Cannot read {s}: {s}\n", .{ args[1], @errorName(err) });
        return err;
    };
    var buffer: [4096]u8 = undefined;
    var output = std.Io.File.stdout().writer(init.io, &buffer);
    if (both or one) try runPart(init.gpa, &output.interface, 1, part1, input);
    if (both or two) try runPart(init.gpa, &output.interface, 2, part2, input);
    try output.interface.flush();
}

fn runPart(backing: Allocator, writer: *std.Io.Writer, number: u8, comptime solve: anytype, input: []const u8) !void {
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const answer = solve(arena.allocator(), input) catch |err| {
        const widened: anyerror = err;
        if (widened == error.NotImplemented) {
            try writer.print("Part {d}: not implemented\n", .{number});
            try writer.flush();
            return;
        }
        return err;
    };
    if (@TypeOf(answer) == []const u8 or @TypeOf(answer) == []u8) {
        try writer.print("Part {d}: {s}\n", .{ number, answer });
    } else {
        try writer.print("Part {d}: {any}\n", .{ number, answer });
    }
    try writer.flush();
}

test "lines: CRLF, blank lines, final newline and empty input" {
    var it = lines("a\r\n\r\nb\n");
    try std.testing.expectEqualStrings("a", it.next().?);
    try std.testing.expectEqualStrings("", it.next().?);
    try std.testing.expectEqualStrings("b", it.next().?);
    try std.testing.expect(it.next() == null);
    it = lines("");
    try std.testing.expect(it.next() == null);
    it = lines("last");
    try std.testing.expectEqualStrings("last", it.next().?);
    try std.testing.expect(it.next() == null);
}

test "integer parsing and overflow" {
    try std.testing.expectEqual(@as(i64, -42), try int(i64, " -42\r"));
    try std.testing.expectError(error.InvalidCharacter, int(i64, "abc"));
    try std.testing.expectError(error.Overflow, int(u8, "256"));
    const a = std.testing.allocator;
    const xs = try ints(i64, a, "1, -2, 3\n", ',');
    defer a.free(xs);
    try std.testing.expectEqualSlices(i64, &.{ 1, -2, 3 }, xs);
    try std.testing.expectError(error.InvalidCharacter, ints(i64, a, "1,no,3", ','));
    const ys = try wordInts(i64, a, " 1\t-2  3\r\n");
    defer a.free(ys);
    try std.testing.expectEqualSlices(i64, &.{ 1, -2, 3 }, ys);
}

test "rectangular grid" {
    const a = std.testing.allocator;
    const g = try grid(a, "abc\r\ndef\n");
    defer g.deinit(a);
    try std.testing.expectEqual(@as(usize, 3), g.width);
    try std.testing.expectEqual(@as(usize, 2), g.height);
    try std.testing.expectEqual(@as(u8, 'e'), g.at(1, 1));
    try std.testing.expectError(error.RaggedGrid, grid(a, "abc\nde"));
    try std.testing.expectError(error.EmptyGrid, grid(a, ""));
}
