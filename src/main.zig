const std = @import("std");

const Sha256 = std.crypto.hash.sha2.Sha256;

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    // const allocator = init.gpa;

    var file_hash: [Sha256.digest_length]u8 = undefined;

    const lf: LockFile = try .acquire(io, init.environ_map);
    defer lf.release(io);

    file_hash = try getHash(io, lf.file);
    std.debug.print("{s}\n", .{file_hash});

    // // poll file then do
    // if (std.mem.eql(u8, file_hash, try getHash(io, lf.file))) {
    //     if (try nvimRunning(io, allocator)) try signalNvim(io, allocator);
    // }
}

/// lock file
/// acquires a lock to prevent multiple instances of the program running
const LockFile = struct {
    file: std.Io.File,

    /// acquire the lockfile
    pub fn acquire(io: std.Io, environ: *std.process.Environ.Map) !LockFile {
        const home_path = environ.get("HOME").?;
        const home = try std.Io.Dir.openDirAbsolute(io, home_path, .{});
        defer home.close(io);

        const tmp = try home.createDirPathOpen(io, "tmp", .{});
        defer tmp.close(io);

        const file = try tmp.createFile(io, "nvim_wal_lock", .{});
        errdefer file.close(io);

        const locked = try file.tryLock(io, .exclusive);
        if (!locked) return error.ApplicationRunning;

        return .{ .file = file };
    }

    /// release lock
    pub fn release(self: *const LockFile, io: std.Io) void {
        self.file.unlock(io);
        self.file.close(io);
    }
};

/// checks if an instance of nvim is running
fn nvimRunning(io: std.Io, allocator: std.mem.Allocator) !bool {
    const result = try std.process.run(allocator, io, .{ .argv = &.{ "pgrep", "-x", "nvim" } });
    return std.mem.eql(u8, result.stdout, "0");
}

/// kills nvim
fn signalNvim(io: std.Io, allocator: std.mem.Allocator) !void {
    const result = try std.process.run(allocator, io, .{ .argv = &.{ "pkill", "SIGUSR1", "nvim" } });
    if (std.mem.eql(u8, result.stdout, "0")) {
        std.log.debug("Signaled nvim instances to reload", .{});
        return;
    }
    return error.FailedToReloadNvim;
}

/// gets a file's hash
/// should be cancelable?
fn getHash(io: std.Io, file: std.Io.File) ![Sha256.digest_length]u8 {
    var hash_buf: [256]u8 = undefined;
    var file_reader = file.reader(io, &hash_buf);
    var hashed = std.Io.Reader.Hashed(Sha256).init(&file_reader.interface, Sha256.init(.{}), &hash_buf);
    while (hashed.reader.discard(.unlimited)) |_| {} else |e| if (e != error.EndOfStream) return e;
    return hashed.hasher.finalResult();
}

//TODO: return struct
fn getHexFromFile(io: std.Io, color_file: std.Io.File) []u8 {
    var read_buf: [256]u8 = undefined;
    var file_reader = color_file.reader(io, &read_buf);
    const reader = &file_reader.interface;
    return try reader.takeDelimiterExclusive('\n');
}

fn copyFile(io: std.Io, environ: *std.process.Environ.Map, src: []const u8, dst: []const u8, skip_if_exist: bool) !bool {
    const home_path = environ.get("HOME").?;
    const home = try std.Io.Dir.openDirAbsolute(io, home_path, .{});
    defer home.close(io);

    const dst_file: ?std.Io.File = undefined;
    dst_file = home.openFile(io, dst, .{}) orelse null;
    if (!dst_file and skip_if_exist) return true;

    const src_file: ?std.Io.File = undefined;
    src_file = home.openFile(io, src, .{}) orelse null;
    if (src_file) |src_handle| {
        // pluh
        _ = src_handle;
    } else {
        return false;
    }
}

const mode = enum {
    dark,
    light,
};
