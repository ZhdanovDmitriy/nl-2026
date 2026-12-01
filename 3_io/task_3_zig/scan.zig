const std = @import("std");

const Signature = struct {
    name: []const u8,
    bytes: []const u8,
};

const signatures = [_]Signature{
    .{ .name = "PNG", .bytes = &[_]u8{ 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A } },
    .{ .name = "JPEG", .bytes = &[_]u8{ 0xFF, 0xD8, 0xFF } },
    .{ .name = "GIF", .bytes = &[_]u8{ 0x47, 0x49, 0x46, 0x38 } },
    .{ .name = "PDF", .bytes = &[_]u8{ 0x25, 0x50, 0x44, 0x46 } },
    .{ .name = "ZIP", .bytes = &[_]u8{ 0x50, 0x4B, 0x03, 0x04 } },
    .{ .name = "ELF", .bytes = &[_]u8{ 0x7F, 0x45, 0x4C, 0x46 } },
};

fn stdoutFile() std.fs.File {
    return if (@hasDecl(std.fs.File, "stdout"))
        std.fs.File.stdout()
    else
        std.io.getStdOut();
}

const Output = struct {
    console: std.fs.File,
    report: std.fs.File,

    fn writeAll(self: *Output, bytes: []const u8) !void {
        try self.console.writeAll(bytes);
        try self.report.writeAll(bytes);
    }

    fn print(self: *Output, comptime fmt: []const u8, args: anytype) !void {
        var buffer: [1024]u8 = undefined;
        const text = try std.fmt.bufPrint(&buffer, fmt, args);
        try self.writeAll(text);
    }
};

fn parseKey(text: []const u8) !u8 {
    if (text.len == 0) return error.InvalidKey;
    if (std.mem.startsWith(u8, text, "0x") or std.mem.startsWith(u8, text, "0X")) {
        return std.fmt.parseInt(u8, text[2..], 16) catch error.InvalidKey;
    }
    return std.fmt.parseInt(u8, text, 10) catch error.InvalidKey;
}

fn hexRange(out: *Output, bytes: []const u8) !void {
    for (bytes, 0..) |b, i| {
        if (i > 0) try out.writeAll(" ");
        try out.print("{x:0>2}", .{b});
    }
}

fn dump(out: *Output, data: []const u8) !void {
    const limit = @min(data.len, 256);
    var offset: usize = 0;
    while (offset < limit) : (offset += 16) {
        const end = @min(offset + 16, limit);
        try out.print("{x:0>8}  ", .{offset});
        var i = offset;
        while (i < offset + 16) : (i += 1) {
            if (i < end) {
                try out.print("{x:0>2} ", .{data[i]});
            } else {
                try out.writeAll("   ");
            }
            if (i == offset + 7) try out.writeAll(" ");
        }
        try out.writeAll(" |");
        i = offset;
        while (i < end) : (i += 1) {
            const b = data[i];
            if (b >= 32 and b < 127) {
                try out.writeAll(&[_]u8{b});
            } else {
                try out.writeAll(".");
            }
        }
        try out.writeAll("|\n");
    }
}

fn run() !void {
    const allocator = std.heap.page_allocator;

    const args = try std.process.argsAlloc(allocator);
    defer std.process.argsFree(allocator, args);
    const first: usize = if (args.len >= 4 and std.mem.eql(u8, args[1], "scan")) 2 else 1;
    if (args.len < first + 2) {
        std.debug.print("usage: scan <file> <key>\n", .{});
        return error.InvalidArgs;
    }

    const key = parseKey(args[first + 1]) catch {
        std.debug.print("error: key must be 0..255 or 0x00..0xFF\n", .{});
        return error.InvalidKey;
    };

    const file = std.fs.cwd().openFile(args[first], .{}) catch |err| {
        std.debug.print("error: cannot open {s}: {s}\n", .{ args[first], @errorName(err) });
        return error.OpenFailed;
    };
    defer file.close();

    const data = file.readToEndAlloc(allocator, 64 * 1024 * 1024) catch |err| {
        std.debug.print("error: cannot read {s}: {s}\n", .{ args[first], @errorName(err) });
        return error.ReadFailed;
    };
    defer allocator.free(data);

    const decoded = try allocator.alloc(u8, data.len);
    defer allocator.free(decoded);
    for (data, 0..) |b, i| decoded[i] = b ^ key;

    const report_file = std.fs.cwd().createFile("scan_report.txt", .{}) catch |err| {
        std.debug.print("error: cannot create scan_report.txt: {s}\n", .{@errorName(err)});
        return error.ReportFailed;
    };
    defer report_file.close();

    var out = Output{ .console = stdoutFile(), .report = report_file };

    try out.writeAll("== hex dump (first 256 bytes) ==\n");
    try dump(&out, data);

    try out.writeAll("\n== matches ==\n");

    const Buffer = struct { name: []const u8, data: []const u8 };
    const buffers = [_]Buffer{
        .{ .name = "raw", .data = data },
        .{ .name = "decoded", .data = decoded },
    };

    var counts = [_][signatures.len]usize{
        [_]usize{0} ** signatures.len,
        [_]usize{0} ** signatures.len,
    };
    var total_matches: usize = 0;

    for (buffers, 0..) |buf, bi| {
        var offset: usize = 0;
        while (offset < buf.data.len) : (offset += 1) {
            for (signatures, 0..) |sig, si| {
                if (offset + sig.bytes.len > buf.data.len) continue;
                if (!std.mem.eql(u8, buf.data[offset .. offset + sig.bytes.len], sig.bytes)) continue;
                counts[bi][si] += 1;
                total_matches += 1;
                try out.print("offset 0x{x:0>8}  buffer={s}  signature={s}\n", .{ offset, buf.name, sig.name });
                const before_start = if (offset > 16) offset - 16 else 0;
                const after_start = offset + sig.bytes.len;
                const after_end = @min(after_start + 16, buf.data.len);
                try out.writeAll("  before: ");
                if (before_start == offset) {
                    try out.writeAll("(none)");
                } else {
                    try hexRange(&out, buf.data[before_start..offset]);
                }
                try out.writeAll("\n  after:  ");
                if (after_start == after_end) {
                    try out.writeAll("(none)");
                } else {
                    try hexRange(&out, buf.data[after_start..after_end]);
                }
                try out.writeAll("\n");
            }
        }
    }

    if (total_matches == 0) {
        try out.writeAll("(no signatures found)\n");
    }

    var raw_total: usize = 0;
    var decoded_total: usize = 0;
    for (counts[0]) |c| raw_total += c;
    for (counts[1]) |c| decoded_total += c;

    try out.writeAll("\n== summary ==\n");
    try out.print("raw matches: {d}, decoded matches: {d}, total: {d}\n", .{ raw_total, decoded_total, total_matches });
    for (signatures, 0..) |sig, si| {
        try out.print("{s}: raw={d} decoded={d}\n", .{ sig.name, counts[0][si], counts[1][si] });
    }
}

pub fn main() void {
    run() catch {
        std.process.exit(1);
    };
}
