const std = @import("std");
const builtin = @import("builtin");
const aoc = @import("aoc.zig");
const Allocator = std.mem.Allocator;

const Dir = struct {
    const UP: u4 = 1 << 0;
    const DOWN: u4 = 1 << 1;
    const LEFT: u4 = 1 << 2;
    const RIGHT: u4 = 1 << 3;
};

const Shape = struct {
    ch: u8,
    mask: u4,
    cost: u64,
};

const SHAPES = [_]Shape{
    .{ .ch = '|', .mask = Dir.UP | Dir.DOWN, .cost = 2 },
    .{ .ch = '-', .mask = Dir.LEFT | Dir.RIGHT, .cost = 3 },
    .{ .ch = 'F', .mask = Dir.DOWN | Dir.RIGHT, .cost = 5 },
    .{ .ch = '7', .mask = Dir.DOWN | Dir.LEFT, .cost = 7 },
    .{ .ch = 'L', .mask = Dir.UP | Dir.RIGHT, .cost = 11 },
    .{ .ch = 'J', .mask = Dir.UP | Dir.LEFT, .cost = 13 },
};

const CHAR_TO_MASK: [256]u4 = blk: {
    var table: [256]u4 = @splat(0);
    for (SHAPES) |s| table[s.ch] = s.mask;
    break :blk table;
};

const CHAR_TO_COST: [256]u64 = blk: {
    var table: [256]u64 = @splat(0);
    for (SHAPES) |s| table[s.ch] = s.cost;
    break :blk table;
};

const MASK_TO_COST: [16]u64 = blk: {
    var table: [16]u64 = @splat(0);
    for (SHAPES) |s| table[s.mask] = s.cost;
    break :blk table;
};

fn nowNs() i128 {
    if (builtin.os.tag == .linux) {
        var ts: std.os.linux.timespec = undefined;
        _ = std.os.linux.clock_gettime(.MONOTONIC, &ts);
        return @as(i128, ts.sec) * 1_000_000_000 + @as(i128, ts.nsec);
    } else if (@hasDecl(std.time, "nanoTimestamp")) {
        return std.time.nanoTimestamp();
    } else {
        return 0;
    }
}

fn formatNs(ns: i128, buf: []u8) []const u8 {
    const abs_ns: u64 = @intCast(@max(ns, 0));
    if (abs_ns < 1_000) {
        return std.fmt.bufPrint(buf, "{d} ns", .{abs_ns}) catch "?";
    } else if (abs_ns < 1_000_000) {
        const whole = abs_ns / 1_000;
        const frac = (abs_ns % 1_000) / 100;
        return std.fmt.bufPrint(buf, "{d}.{d} us", .{ whole, frac }) catch "?";
    } else if (abs_ns < 1_000_000_000) {
        const whole = abs_ns / 1_000_000;
        const frac = (abs_ns % 1_000_000) / 10_000;
        return std.fmt.bufPrint(buf, "{d}.{d:0>2} ms", .{ whole, frac }) catch "?";
    } else {
        const whole = abs_ns / 1_000_000_000;
        const frac = (abs_ns % 1_000_000_000) / 1_000_000;
        return std.fmt.bufPrint(buf, "{d}.{d:0>3} s", .{ whole, frac }) catch "?";
    }
}

fn parseBorrowedGrid(allocator: Allocator, input: []const u8) !aoc.Grid {
    const trimmed = std.mem.trimEnd(u8, input, "\r\n");
    return aoc.grid(allocator, trimmed);
}

fn computePrintTime(cells: []const u8, w: usize, h: usize) u64 {
    var total: u64 = 0;
    for (0..h) |r| {
        const row_offset = r * w;
        const row_factor: u64 = 1 + @as(u64, r);
        for (0..w) |c| {
            const base_cost = CHAR_TO_COST[cells[row_offset + c]];
            if (base_cost > 0) {
                total += base_cost * (row_factor + 1000 * @as(u64, c));
            }
        }
    }
    return total;
}

fn deduceForced(allocator: Allocator, cells: []u8, w: usize, h: usize) !void {
    const n = h * w;
    if (n == 0) return;

    const queue = try allocator.alloc(u32, n);
    defer allocator.free(queue);
    const in_queue = try allocator.alloc(bool, n);
    defer allocator.free(in_queue);
    @memset(in_queue, false);

    var q_head: usize = 0;
    var q_tail: usize = 0;

    for (0..n) |i| {
        if (cells[i] == '.') {
            queue[q_tail] = @intCast(i);
            q_tail += 1;
            in_queue[i] = true;
        }
    }

    while (q_head != q_tail) {
        const idx = queue[q_head];
        q_head = (q_head + 1) % n;
        in_queue[idx] = false;

        if (cells[idx] != '.') continue;

        const r = idx / w;
        const c = idx % w;

        var required: u4 = 0;
        var forbidden: u4 = 0;

        if (r == 0) {
            forbidden |= Dir.UP;
        } else {
            const nb = cells[idx - w];
            if (nb == '#') forbidden |= Dir.UP else {
                const m = CHAR_TO_MASK[nb];
                if (m != 0) {
                    if ((m & Dir.DOWN) != 0) required |= Dir.UP else forbidden |= Dir.UP;
                }
            }
        }

        if (r + 1 == h) {
            forbidden |= Dir.DOWN;
        } else {
            const nb = cells[idx + w];
            if (nb == '#') forbidden |= Dir.DOWN else {
                const m = CHAR_TO_MASK[nb];
                if (m != 0) {
                    if ((m & Dir.UP) != 0) required |= Dir.DOWN else forbidden |= Dir.DOWN;
                }
            }
        }

        if (c == 0) {
            forbidden |= Dir.LEFT;
        } else {
            const nb = cells[idx - 1];
            if (nb == '#') forbidden |= Dir.LEFT else {
                const m = CHAR_TO_MASK[nb];
                if (m != 0) {
                    if ((m & Dir.RIGHT) != 0) required |= Dir.LEFT else forbidden |= Dir.LEFT;
                }
            }
        }

        if (c + 1 == w) {
            forbidden |= Dir.RIGHT;
        } else {
            const nb = cells[idx + 1];
            if (nb == '#') forbidden |= Dir.RIGHT else {
                const m = CHAR_TO_MASK[nb];
                if (m != 0) {
                    if ((m & Dir.LEFT) != 0) required |= Dir.RIGHT else forbidden |= Dir.RIGHT;
                }
            }
        }

        var match_count: usize = 0;
        var deduced_ch: u8 = '.';
        for (SHAPES) |s| {
            if ((s.mask & required) == required and (s.mask & forbidden) == 0) {
                match_count += 1;
                deduced_ch = s.ch;
            }
        }

        if (match_count == 1) {
            cells[idx] = deduced_ch;

            if (r > 0) {
                const up_idx: u32 = @intCast(idx - w);
                if (cells[up_idx] == '.' and !in_queue[up_idx]) {
                    in_queue[up_idx] = true;
                    queue[q_tail] = up_idx;
                    q_tail = (q_tail + 1) % n;
                }
            }
            if (r + 1 < h) {
                const down_idx: u32 = @intCast(idx + w);
                if (cells[down_idx] == '.' and !in_queue[down_idx]) {
                    in_queue[down_idx] = true;
                    queue[q_tail] = down_idx;
                    q_tail = (q_tail + 1) % n;
                }
            }
            if (c > 0) {
                const left_idx: u32 = @intCast(idx - 1);
                if (cells[left_idx] == '.' and !in_queue[left_idx]) {
                    in_queue[left_idx] = true;
                    queue[q_tail] = left_idx;
                    q_tail = (q_tail + 1) % n;
                }
            }
            if (c + 1 < w) {
                const right_idx: u32 = @intCast(idx + 1);
                if (cells[right_idx] == '.' and !in_queue[right_idx]) {
                    in_queue[right_idx] = true;
                    queue[q_tail] = right_idx;
                    q_tail = (q_tail + 1) % n;
                }
            }
        }
    }
}

const EdgeState = enum(u8) {
    unknown,
    present,
    absent,
};

const Edge = struct {
    u: u32,
    v: u32,
    dir_u: u4,
    dir_v: u4,
};

const TrailEntry = union(enum) {
    edge_state: struct { idx: u32, old: EdgeState },
    present_cnt: struct { idx: u32, old: u8 },
    unknown_cnt: struct { idx: u32, old: u8 },
    other_end: struct { idx: u32, old: u32 },
    total_present: u32,
};

const TarjanFrame = struct {
    u: u32,
    parent: u32,
    edge_i: u8,
    children: u8,
};

const SolveStats = struct {
    branches: usize = 0,
    global_checks: usize = 0,
};

const LoopSolver = struct {
    allocator: Allocator,
    num_verts: u32,
    edges: []Edge,
    edge_state: []EdgeState,

    adj_edges: [][4]u32,
    adj_neighbors: [][4]u32,
    adj_len: []u8,
    parity: []u1,

    present_cnt: []u8,
    unknown_cnt: []u8,
    other_end: []u32,
    total_present: u32,

    record_trail: bool,
    trail: std.ArrayList(TrailEntry),
    prop_queue: []u32,

    disc: []u32,
    low: []u32,
    visited: []bool,
    dfs_stack: []u32,
    tarjan_stack: []TarjanFrame,

    stats: SolveStats = .{},

    fn deinit(self: *LoopSolver) void {
        self.allocator.free(self.edges);
        self.allocator.free(self.edge_state);
        self.allocator.free(self.adj_edges);
        self.allocator.free(self.adj_neighbors);
        self.allocator.free(self.adj_len);
        self.allocator.free(self.parity);
        self.allocator.free(self.present_cnt);
        self.allocator.free(self.unknown_cnt);
        self.allocator.free(self.other_end);
        self.trail.deinit(self.allocator);
        self.allocator.free(self.prop_queue);
        self.allocator.free(self.disc);
        self.allocator.free(self.low);
        self.allocator.free(self.visited);
        self.allocator.free(self.dfs_stack);
        self.allocator.free(self.tarjan_stack);
    }

    fn undoTo(self: *LoopSolver, target_len: usize) void {
        while (self.trail.items.len > target_len) {
            const entry = self.trail.pop().?;
            switch (entry) {
                .edge_state => |e| self.edge_state[e.idx] = e.old,
                .present_cnt => |p| self.present_cnt[p.idx] = p.old,
                .unknown_cnt => |u| self.unknown_cnt[u.idx] = u.old,
                .other_end => |o| self.other_end[o.idx] = o.old,
                .total_present => |tp| self.total_present = tp,
            }
        }
    }

    inline fn findEdgeBetween(self: *const LoopSolver, a: u32, b: u32) ?u32 {
        const len = self.adj_len[a];
        for (0..len) |i| {
            if (self.adj_neighbors[a][i] == b) {
                return self.adj_edges[a][i];
            }
        }
        return null;
    }

    fn setEdgePresent(self: *LoopSolver, e_idx: u32, q_tail: *usize) !bool {
        const st = self.edge_state[e_idx];
        if (st == .present) return true;
        if (st == .absent) return false;

        if (self.record_trail) {
            try self.trail.append(self.allocator, .{ .edge_state = .{ .idx = e_idx, .old = st } });
        }
        self.edge_state[e_idx] = .present;

        const e = self.edges[e_idx];
        const u = e.u;
        const v = e.v;

        if (self.record_trail) {
            try self.trail.append(self.allocator, .{ .present_cnt = .{ .idx = u, .old = self.present_cnt[u] } });
            try self.trail.append(self.allocator, .{ .unknown_cnt = .{ .idx = u, .old = self.unknown_cnt[u] } });
            try self.trail.append(self.allocator, .{ .present_cnt = .{ .idx = v, .old = self.present_cnt[v] } });
            try self.trail.append(self.allocator, .{ .unknown_cnt = .{ .idx = v, .old = self.unknown_cnt[v] } });
            try self.trail.append(self.allocator, .{ .total_present = self.total_present });
        }

        self.present_cnt[u] += 1;
        self.unknown_cnt[u] -= 1;
        self.present_cnt[v] += 1;
        self.unknown_cnt[v] -= 1;

        if (self.present_cnt[u] > 2 or self.present_cnt[v] > 2) return false;

        self.total_present += 1;

        if (self.other_end[u] == v) {
            if (self.total_present != self.num_verts) return false;
        } else {
            const a = self.other_end[u];
            const b = self.other_end[v];

            if (self.record_trail) {
                try self.trail.append(self.allocator, .{ .other_end = .{ .idx = a, .old = self.other_end[a] } });
                try self.trail.append(self.allocator, .{ .other_end = .{ .idx = b, .old = self.other_end[b] } });
            }
            self.other_end[a] = b;
            self.other_end[b] = a;

            if (self.total_present + 1 < self.num_verts) {
                if (self.findEdgeBetween(a, b)) |closing_edge| {
                    if (closing_edge != e_idx) {
                        if (self.edge_state[closing_edge] == .present) return false;
                        if (self.edge_state[closing_edge] == .unknown) {
                            if (!try self.setEdgeAbsent(closing_edge, q_tail)) return false;
                        }
                    }
                }
            }
        }

        self.prop_queue[q_tail.*] = u;
        q_tail.* += 1;
        self.prop_queue[q_tail.*] = v;
        q_tail.* += 1;
        return true;
    }

    fn setEdgeAbsent(self: *LoopSolver, e_idx: u32, q_tail: *usize) !bool {
        const st = self.edge_state[e_idx];
        if (st == .absent) return true;
        if (st == .present) return false;

        if (self.record_trail) {
            try self.trail.append(self.allocator, .{ .edge_state = .{ .idx = e_idx, .old = st } });
        }
        self.edge_state[e_idx] = .absent;

        const e = self.edges[e_idx];
        const u = e.u;
        const v = e.v;

        if (self.record_trail) {
            try self.trail.append(self.allocator, .{ .unknown_cnt = .{ .idx = u, .old = self.unknown_cnt[u] } });
            try self.trail.append(self.allocator, .{ .unknown_cnt = .{ .idx = v, .old = self.unknown_cnt[v] } });
        }

        self.unknown_cnt[u] -= 1;
        if (self.present_cnt[u] + self.unknown_cnt[u] < 2) return false;

        self.unknown_cnt[v] -= 1;
        if (self.present_cnt[v] + self.unknown_cnt[v] < 2) return false;

        self.prop_queue[q_tail.*] = u;
        q_tail.* += 1;
        self.prop_queue[q_tail.*] = v;
        q_tail.* += 1;
        return true;
    }

    fn propagate(self: *LoopSolver, initial_q_tail: usize) !bool {
        var q_head: usize = 0;
        var q_tail: usize = initial_q_tail;

        while (q_head < q_tail) {
            const u = self.prop_queue[q_head];
            q_head += 1;

            const p = self.present_cnt[u];
            const unk = self.unknown_cnt[u];

            if (p > 2 or p + unk < 2) return false;
            if (unk == 0) continue;

            if (p == 2) {
                const len = self.adj_len[u];
                for (0..len) |i| {
                    const e_idx = self.adj_edges[u][i];
                    if (self.edge_state[e_idx] == .unknown) {
                        if (!try self.setEdgeAbsent(e_idx, &q_tail)) return false;
                    }
                }
            } else if (p + unk == 2) {
                const len = self.adj_len[u];
                for (0..len) |i| {
                    const e_idx = self.adj_edges[u][i];
                    if (self.edge_state[e_idx] == .unknown) {
                        if (!try self.setEdgePresent(e_idx, &q_tail)) return false;
                    }
                }
            }
        }
        return true;
    }

    fn checkGlobal(self: *LoopSolver) bool {
        if (self.total_present == self.num_verts) return true;
        self.stats.global_checks += 1;

        @memset(self.disc, 0);
        var timer: u32 = 1;
        self.disc[0] = 1;
        self.low[0] = 1;
        self.tarjan_stack[0] = .{ .u = 0, .parent = std.math.maxInt(u32), .edge_i = 0, .children = 0 };
        var sp: usize = 1;
        var visited_count: u32 = 1;

        while (sp > 0) {
            const top = &self.tarjan_stack[sp - 1];
            const u = top.u;

            if (top.edge_i < self.adj_len[u]) {
                const idx = top.edge_i;
                top.edge_i += 1;

                const e_idx = self.adj_edges[u][idx];
                if (self.edge_state[e_idx] == .absent) continue;

                const v = self.adj_neighbors[u][idx];
                if (v == top.parent) continue;

                if (self.disc[v] == 0) {
                    top.children += 1;
                    timer += 1;
                    self.disc[v] = timer;
                    self.low[v] = timer;
                    visited_count += 1;
                    self.tarjan_stack[sp] = .{ .u = v, .parent = u, .edge_i = 0, .children = 0 };
                    sp += 1;
                } else if (self.disc[v] < self.low[u]) {
                    self.low[u] = self.disc[v];
                }
            } else {
                sp -= 1;
                if (sp > 0) {
                    const p = self.tarjan_stack[sp - 1].u;
                    if (self.low[u] < self.low[p]) {
                        self.low[p] = self.low[u];
                    }
                    if (self.low[u] > self.disc[p]) return false;
                    if (p != 0 and self.low[u] >= self.disc[p]) return false;
                } else {
                    if (top.children > 1) return false;
                }
            }
        }

        if (visited_count != self.num_verts) return false;

        @memset(self.visited, false);
        for (0..self.num_verts) |start_idx| {
            const s: u32 = @intCast(start_idx);
            if (self.visited[s] or self.unknown_cnt[s] == 0) continue;

            var q_sp: usize = 1;
            self.dfs_stack[0] = s;
            self.visited[s] = true;

            var black_need: i32 = 0;
            var white_need: i32 = 0;

            while (q_sp > 0) {
                q_sp -= 1;
                const u = self.dfs_stack[q_sp];
                const need: i32 = @as(i32, 2) - @as(i32, self.present_cnt[u]);
                if (self.parity[u] == 0) black_need += need else white_need += need;

                const len = self.adj_len[u];
                for (0..len) |i| {
                    const e_idx = self.adj_edges[u][i];
                    if (self.edge_state[e_idx] != .unknown) continue;
                    const v = self.adj_neighbors[u][i];
                    if (!self.visited[v]) {
                        self.visited[v] = true;
                        self.dfs_stack[q_sp] = v;
                        q_sp += 1;
                    }
                }
            }

            if (black_need != white_need) return false;
        }

        return true;
    }

    fn chooseBranchEdge(self: *const LoopSolver) ?u32 {
        var best_edge: ?u32 = null;
        var best_score: u8 = 255;

        for (self.edges, 0..) |e, idx| {
            if (self.edge_state[idx] != .unknown) continue;

            const pu = self.present_cnt[e.u];
            const pv = self.present_cnt[e.v];
            const uu = self.unknown_cnt[e.u];
            const uv = self.unknown_cnt[e.v];

            var score: u8 = 10;
            if ((pu == 1 and uu == 2) or (pv == 1 and uv == 2)) {
                score = 1;
            } else if ((pu == 0 and uu == 3) or (pv == 0 and uv == 3)) {
                score = 2;
            } else if (pu == 1 or pv == 1) {
                score = 3;
            }

            if (score < best_score) {
                best_score = score;
                best_edge = @intCast(idx);
                if (score == 1) return best_edge;
            }
        }

        return best_edge;
    }

    fn search(self: *LoopSolver) !bool {
        if (self.total_present == self.num_verts) return true;

        const branch_e = self.chooseBranchEdge() orelse return false;
        self.stats.branches += 1;
        const saved_trail = self.trail.items.len;

        var q_tail: usize = 0;
        if (try self.setEdgePresent(branch_e, &q_tail)) {
            if (try self.propagate(q_tail)) {
                if (self.checkGlobal()) {
                    if (try self.search()) return true;
                }
            }
        }
        self.undoTo(saved_trail);

        q_tail = 0;
        if (try self.setEdgeAbsent(branch_e, &q_tail)) {
            if (try self.propagate(q_tail)) {
                if (self.checkGlobal()) {
                    if (try self.search()) return true;
                }
            }
        }
        self.undoTo(saved_trail);

        return false;
    }
};

const Part2Result = struct {
    score: u64,
    build_prop_ns: i128,
    search_ns: i128,
    stats: SolveStats,
};

fn solveSingleLoop(allocator: Allocator, grid: aoc.Grid) !Part2Result {
    const t_build_start = nowNs();

    const h = grid.height;
    const w = grid.width;

    const cell_to_vert = try allocator.alloc(u32, h * w);
    defer allocator.free(cell_to_vert);
    @memset(cell_to_vert, std.math.maxInt(u32));

    var vert_coords = std.ArrayList(u32).empty;
    defer vert_coords.deinit(allocator);
    try vert_coords.ensureTotalCapacity(allocator, h * w);

    for (0..h) |r| {
        const row = grid.rows[r];
        const row_offset = r * w;
        for (0..w) |c| {
            if (row[c] != '#') {
                const cell_idx: u32 = @intCast(row_offset + c);
                const v_id: u32 = @intCast(vert_coords.items.len);
                cell_to_vert[cell_idx] = v_id;
                vert_coords.appendAssumeCapacity(cell_idx);
            }
        }
    }

    const num_verts: u32 = @intCast(vert_coords.items.len);
    if (num_verts == 0) return .{ .score = 0, .build_prop_ns = 0, .search_ns = 0, .stats = .{} };
    if (num_verts < 4) return error.NoValidSingleLoopFound;

    var edge_list = std.ArrayList(Edge).empty;
    defer edge_list.deinit(allocator);
    try edge_list.ensureTotalCapacity(allocator, @as(usize, num_verts) * 2);

    const adj_edges = try allocator.alloc([4]u32, num_verts);
    const adj_neighbors = try allocator.alloc([4]u32, num_verts);
    const adj_len = try allocator.alloc(u8, num_verts);
    const parity = try allocator.alloc(u1, num_verts);
    @memset(adj_len, 0);

    for (vert_coords.items, 0..) |cell_idx, idx| {
        const u: u32 = @intCast(idx);
        const r = cell_idx / w;
        const c = cell_idx % w;
        parity[u] = @intCast((r + c) & 1);

        if (c + 1 < w) {
            const v = cell_to_vert[cell_idx + 1];
            if (v != std.math.maxInt(u32)) {
                const e_idx: u32 = @intCast(edge_list.items.len);
                edge_list.appendAssumeCapacity(.{ .u = u, .v = v, .dir_u = Dir.RIGHT, .dir_v = Dir.LEFT });
                adj_edges[u][adj_len[u]] = e_idx;
                adj_neighbors[u][adj_len[u]] = v;
                adj_len[u] += 1;
                adj_edges[v][adj_len[v]] = e_idx;
                adj_neighbors[v][adj_len[v]] = u;
                adj_len[v] += 1;
            }
        }

        if (r + 1 < h) {
            const v = cell_to_vert[cell_idx + w];
            if (v != std.math.maxInt(u32)) {
                const e_idx: u32 = @intCast(edge_list.items.len);
                edge_list.appendAssumeCapacity(.{ .u = u, .v = v, .dir_u = Dir.DOWN, .dir_v = Dir.UP });
                adj_edges[u][adj_len[u]] = e_idx;
                adj_neighbors[u][adj_len[u]] = v;
                adj_len[u] += 1;
                adj_edges[v][adj_len[v]] = e_idx;
                adj_neighbors[v][adj_len[v]] = u;
                adj_len[v] += 1;
            }
        }
    }

    const num_edges = edge_list.items.len;
    const edge_state = try allocator.alloc(EdgeState, num_edges);
    @memset(edge_state, .unknown);

    const present_cnt = try allocator.alloc(u8, num_verts);
    const unknown_cnt = try allocator.alloc(u8, num_verts);
    const other_end = try allocator.alloc(u32, num_verts);
    @memset(present_cnt, 0);
    for (0..num_verts) |i| {
        unknown_cnt[i] = adj_len[i];
        other_end[i] = @intCast(i);
    }

    var solver = LoopSolver{
        .allocator = allocator,
        .num_verts = num_verts,
        .edges = try edge_list.toOwnedSlice(allocator),
        .edge_state = edge_state,
        .adj_edges = adj_edges,
        .adj_neighbors = adj_neighbors,
        .adj_len = adj_len,
        .parity = parity,
        .present_cnt = present_cnt,
        .unknown_cnt = unknown_cnt,
        .other_end = other_end,
        .total_present = 0,
        .record_trail = false,
        .trail = std.ArrayList(TrailEntry).empty,
        .prop_queue = try allocator.alloc(u32, num_edges * 4 + num_verts * 2),
        .disc = try allocator.alloc(u32, num_verts),
        .low = try allocator.alloc(u32, num_verts),
        .visited = try allocator.alloc(bool, num_verts),
        .dfs_stack = try allocator.alloc(u32, num_verts),
        .tarjan_stack = try allocator.alloc(TarjanFrame, num_verts),
    };
    defer solver.deinit();

    var q_tail: usize = 0;
    for (0..num_verts) |i| {
        if (solver.unknown_cnt[i] == 2) {
            solver.prop_queue[q_tail] = @intCast(i);
            q_tail += 1;
        }
    }

    for (vert_coords.items, 0..) |cell_idx, idx| {
        const u: u32 = @intCast(idx);
        const r = cell_idx / w;
        const c = cell_idx % w;
        const mask = CHAR_TO_MASK[grid.rows[r][c]];
        if (mask != 0) {
            var found_dirs: u4 = 0;
            const len = solver.adj_len[u];
            for (0..len) |i| {
                const e_idx = solver.adj_edges[u][i];
                const e = solver.edges[e_idx];
                const dir = if (e.u == u) e.dir_u else e.dir_v;
                if ((mask & dir) != 0) {
                    found_dirs |= dir;
                    if (!try solver.setEdgePresent(e_idx, &q_tail)) return error.NoValidSingleLoopFound;
                } else {
                    if (!try solver.setEdgeAbsent(e_idx, &q_tail)) return error.NoValidSingleLoopFound;
                }
            }
            if (found_dirs != mask) return error.NoValidSingleLoopFound;
        }
    }

    if (!try solver.propagate(q_tail)) return error.NoValidSingleLoopFound;
    const t_build_end = nowNs();

    if (solver.total_present != solver.num_verts) {
        solver.record_trail = true;
        if (!solver.checkGlobal()) return error.NoValidSingleLoopFound;
        if (!try solver.search()) return error.NoValidSingleLoopFound;
    }
    const t_search_end = nowNs();

    var total: u64 = 0;
    for (vert_coords.items, 0..) |cell_idx, idx| {
        const u: u32 = @intCast(idx);
        var mask: u4 = 0;
        const len = solver.adj_len[u];
        for (0..len) |i| {
            const e_idx = solver.adj_edges[u][i];
            if (solver.edge_state[e_idx] == .present) {
                const e = solver.edges[e_idx];
                mask |= if (e.u == u) e.dir_u else e.dir_v;
            }
        }
        const r: u64 = cell_idx / w;
        const c: u64 = cell_idx % w;
        total += MASK_TO_COST[mask] * (1 + r + 1000 * c);
    }

    return .{
        .score = total,
        .build_prop_ns = t_build_end - t_build_start,
        .search_ns = t_search_end - t_build_end,
        .stats = solver.stats,
    };
}

pub fn part1(allocator: Allocator, input: []const u8) !u64 {
    const t0 = nowNs();
    const g = try parseBorrowedGrid(allocator, input);
    defer g.deinit(allocator);

    const cells = try allocator.alloc(u8, g.height * g.width);
    defer allocator.free(cells);
    for (g.rows, 0..) |row, r| {
        @memcpy(cells[r * g.width .. (r + 1) * g.width], row);
    }
    const t1 = nowNs();

    try deduceForced(allocator, cells, g.width, g.height);
    const score = computePrintTime(cells, g.width, g.height);
    const t2 = nowNs();

    if (!builtin.is_test) {
        var b_parse: [32]u8 = undefined;
        var b_p1: [32]u8 = undefined;
        var b_tot: [32]u8 = undefined;
        std.debug.print(
            "[day09 p1] parse: {s} | deduce: {s} | total: {s}\n",
            .{ formatNs(t1 - t0, &b_parse), formatNs(t2 - t1, &b_p1), formatNs(t2 - t0, &b_tot) },
        );
    }

    return score;
}

pub fn part2(allocator: Allocator, input: []const u8) !u64 {
    const t0 = nowNs();
    const g = try parseBorrowedGrid(allocator, input);
    defer g.deinit(allocator);
    const t1 = nowNs();

    const p2_res = try solveSingleLoop(allocator, g);
    const t2 = nowNs();

    if (!builtin.is_test) {
        var b_parse: [32]u8 = undefined;
        var b_bp: [32]u8 = undefined;
        var b_srch: [32]u8 = undefined;
        var b_tot: [32]u8 = undefined;
        std.debug.print(
            "[day09 p2] parse: {s} | build+prop: {s} | search: {s} (branches={d}, global_checks={d}) | total: {s}\n",
            .{
                formatNs(t1 - t0, &b_parse),
                formatNs(p2_res.build_prop_ns, &b_bp),
                formatNs(p2_res.search_ns, &b_srch),
                p2_res.stats.branches,
                p2_res.stats.global_checks,
                formatNs(t2 - t0, &b_tot),
            },
        );
    }

    return p2_res.score;
}

pub fn main(init: std.process.Init) !void {
    try aoc.run(init, part1, part2);
}

test "part 1 and part 2 examples" {
    const alloc = std.testing.allocator;

    const ex1 =
        \\...#..
        \\......
        \\F...F.
        \\L..7..
        \\......
        \\...#..
    ;
    try std.testing.expectEqual(@as(u64, 290521), try part1(alloc, ex1));
    try std.testing.expectEqual(@as(u64, 662985), try part2(alloc, ex1));

    const ex2 =
        \\F-7
        \\|#|
        \\L-J
    ;
    try std.testing.expectEqual(@as(u64, 50104), try part1(alloc, ex2));

    const ex3 =
        \\..........
        \\.|.F..|...
        \\..|....-..
        \\...L.F-..J
        \\L...#...-.
        \\.....-...|
        \\..7#L..|..
        \\|.........
        \\..||..-.-.
        \\..........
    ;
    try std.testing.expectEqual(@as(u64, 1853455), try part1(alloc, ex3));
    try std.testing.expectEqual(@as(u64, 2663193), try part2(alloc, ex3));
}

test {
    _ = aoc;
}
