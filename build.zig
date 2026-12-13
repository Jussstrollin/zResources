const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.graph.host;
    const optimize = b.standardOptimizeOption(.{});
    
    const resources_mod = b.addModule("resources", .{
        .root_source_file = b.path("src/Resources.zig"),
        .target = target,
        .optimize = optimize,
    });

    const logger_dep = b.dependency("logger", .{});
    const raylib_dep = b.dependency("raylib_zig", .{});
    resources_mod.addImport("logger", logger_dep.module("logger"));
    resources_mod.addImport("raylib", raylib_dep.module("raylib"));

    const exe = b.addExecutable(.{
        .name = "ResourcesMain",
        .root_module = b.createModule(.{
            .root_source_file = b.path("./src/main.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    exe.root_module.addImport("Resources", resources_mod);
    exe.root_module.addImport("logger", logger_dep.module("logger"));
    exe.root_module.addImport("raylib", raylib_dep.module("raylib"));
    exe.root_module.addImport("resources", resources_mod);

    b.installArtifact(exe);
}
