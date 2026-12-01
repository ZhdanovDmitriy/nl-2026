const std = @import("std");
const builtin = @import("builtin");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const exe = if (builtin.zig_version.minor >= 15)
        b.addExecutable(.{
            .name = "scan",
            .root_module = b.createModule(.{
                .root_source_file = b.path("scan.zig"),
                .target = target,
                .optimize = optimize,
            }),
        })
    else
        b.addExecutable(.{
            .name = "scan",
            .root_source_file = b.path("scan.zig"),
            .target = target,
            .optimize = optimize,
        });

    b.installArtifact(exe);

    const run_cmd = b.addRunArtifact(exe);
    run_cmd.step.dependOn(b.getInstallStep());
    if (b.args) |args| run_cmd.addArgs(args);

    const run_step = b.step("run", "Run the signature scanner");
    run_step.dependOn(&run_cmd.step);
}
