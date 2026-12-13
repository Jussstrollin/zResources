const std = @import("std");
const rLib = @import("raylib");

const Logger = @import("logger").Logger;

pub const Resources = struct {
    pub const Log               = Logger.LogMixin.Log;
    logger:                     *Logger,

    ioInstance:                 std.Io,
    currentWorkingDir:          std.Io.Dir,

    arena:                      std.heap.ArenaAllocator,
    allocator:                  std.mem.Allocator,

    resourcesDirPath:           ?[]const u8 = null,
    loadedTextures:             std.StringHashMap(TextureFile),
    texturesLoaded:             bool = false,
    defaultTexture:             ?TextureFile = null,

    pub fn init(ioInstance: std.Io, cwd: std.Io.Dir, resDirRelativeToCwd: ?[]const u8, logger: *Logger) !*Resources {
        const r = try std.heap.page_allocator.create(Resources);
        errdefer std.heap.page_allocator.destroy(r);

        r.* = Resources {
            .logger             = logger,
            .arena              = std.heap.ArenaAllocator.init(std.heap.page_allocator),
            .ioInstance         = ioInstance,
            .currentWorkingDir  = cwd,
            // SAFETY: needs arena to be set.
            .allocator          = undefined,
            // SAFETY: needs allocator set first.
            .loadedTextures     = undefined,
        };

        r.*.allocator = r.arena.allocator();
        errdefer r.arena.deinit();

        if (resDirRelativeToCwd != null)
            try r.setResourceDir(resDirRelativeToCwd.?);

        r.loadedTextures = .init(r.allocator);

        try r.Log("Resources : Init done", .{}, .Log);

        return r;
    }

    /// NOTE:
    ///     this must be called BEFORE ```loadTextures(..)``` are called!
    pub fn setResourceDir(self: *Resources, relativeResourceDir: []const u8) !void {
        const cwdPath_buf = try self.allocator.alloc(u8, std.fs.max_name_bytes);
        const end = try self.currentWorkingDir.realPath(self.ioInstance, cwdPath_buf);
        const cwdPath_buf_clean = cwdPath_buf[0..end];
        try self.Log("Resources : resolved cwd [{s}]", .{ cwdPath_buf_clean }, .Debug);

        const resolvedPath = try std.fs.path.join(
            self.allocator,
            &.{
                cwdPath_buf_clean,
                relativeResourceDir
            }
        );

        const _stat = self.currentWorkingDir.statFile(self.ioInstance, resolvedPath, .{})
            catch |err| {
                try self.Log("Resources : [{s}] could not be openen due to [{s}]", .{resolvedPath, @errorName(err)}, .Error);
                return err;
            };

        if (_stat.kind != .directory) {
            try self.Log("Resources : [{s}] is NOT a valid directory!", .{resolvedPath}, .Error);
            return error.InvalidResourceDirectory;
        }

        self.resourcesDirPath = resolvedPath;
        try self.Log("Resources : Successfully set resourceDir to [{s}]",
            .{ self.resourcesDirPath.? },
            .Log
        );
    }

    pub fn loadTextures(self: *Resources) !void {
        const dirPath = self.resourcesDirPath orelse {
            try self.Log("Resources : loadTextures : setResourceDir was not called!", .{}, .Error);
            return error.ResourceDirNotSet;
        };

        const resourceDir = try std.Io.Dir.openDirAbsolute(
            self.ioInstance,
            dirPath,
            .{ .iterate = true }
        );

        const validEntries = try self.allocator.create(std.ArrayList(TextureFile));
        errdefer self.allocator.destroy(validEntries);
        validEntries.* = .empty;

        var walker = try resourceDir.walk(self.allocator);
        while (try walker.next(self.ioInstance)) |entry| {
            if (entry.kind == .file) {
                try self.tryLoad(entry, validEntries);
            } else { continue; }
        }

        for (validEntries.items) |e| {
            try self.loadedTextures.put(e.textureKey, e);
        }
        self.texturesLoaded = true;
    }

    /// Loads a fallback texture from a path relative to the process cwd
    /// (NOT relative to resourcesDirPath). Stored on `defaultTexture`;
    /// `getTexture` returns it for unknown keys.
    pub fn SetDefaultTex(self: *Resources, path: [:0]const u8) !void {
        const texture = rLib.loadTexture(path) catch |err| {
            try self.Log("Resources : SetDefaultTex : cannot load [{s}], due to {s}",
                .{ path, @errorName(err) },
                .Error
            );
            return err;
        };

        self.defaultTexture = TextureFile {
            .directoryFrom  = self.currentWorkingDir,
            .kind           = .file,
            .baseName       = try self.allocator.dupeSentinel(u8, std.fs.path.basename(path), 0),
            .fullPath       = try self.allocator.dupeSentinel(u8, path, 0),
            .textureKey     = try self.allocator.dupe(u8, "default"),
            .texture        = texture,
        };

        try self.Log("Resources : SetDefaultTex : default texture set to [{s}]", .{path}, .Log);
    }

    pub fn getTexture(self: *Resources, key: []const u8) !TextureFile {
        if (self.defaultTexture == null) {
            self.Log("Resources : getTexture : called before a defualt texture is set!", .{}, .Error) catch {};
            return error.DefaultTextureNotSet;
        }

        if (!self.texturesLoaded) {
            self.Log("Resources : getTexture : called before loadTextures!", .{}, .Warning) catch {};
            return error.FetchBeforeTextureLoad;
        }

        if (self.loadedTextures.get(key)) |found| {
            return found;
        }

        if (self.defaultTexture) |def| {
            self.Log("Resources : getTexture : [{s}] not found, using default", .{key}, .Warning) catch {};
            return def;
        }

        return error.ReachedUnreachableState;
    }


    fn tryLoad(
        self: *Resources,
        entry: std.Io.Dir.Walker.Entry,
        list: *std.ArrayList(TextureFile)
    ) !void {
        const name_IOS = std.mem.indexOfScalar(u8, entry.basename, '.');
        const key_IOS = std.mem.indexOfScalar(u8, entry.path, '.');

        if (name_IOS == null) {
            try self.Log("Resources : tryLoad : cannot load [{s}], invalid file!",
                .{entry.basename},
                .Warning
            );
            return;
        }
        const ext = entry.basename[name_IOS.?+1..];
        if (!std.mem.eql(u8, ext, "png")) {
            try self.Log("Resources : tryLoad : [{s}] has an invalid extension of [{s}]",
                .{entry.basename, ext},
                .Warning
            );
            return;
        }

        if (key_IOS == null) {
            try self.Log("Resources : tryLoad : cannot create key for [{s}]]", 
                .{entry.path},
                .Warning
            );
            return;
        }
        const key = entry.path[0..key_IOS.?];

        const resolvedPath = try std.fs.path.joinZ(self.allocator, &.{ self.resourcesDirPath.?, entry.path });

        // WHAT THE FUCKKKK, GOING TO FUNC DEF DOESNT EVEN STATE IT NEEDS TO BE RELATIVE TO CWD!!!!!
        // AND ERRORS TO "LOADTEXTURE" NOT VERY FUCKING DESCRIPTIVE!
        const texture = rLib.loadTexture(resolvedPath) catch |err| {
            try self.Log("Resources : tryLoad : cannot load texture [{s}], due to {s}",
                .{entry.path, @errorName(err)},
                .Warning
            );
            return err;
        };

        const TextureEntry = TextureFile {
            .directoryFrom  = entry.dir,
            .kind           = entry.kind,
            .baseName       = try self.allocator.dupeSentinel(u8, entry.basename, 0),
            .fullPath       = try self.allocator.dupeSentinel(u8, entry.path, 0),
            .textureKey     = try self.allocator.dupe(u8, key),
            .texture        = texture,
        };

        try list.append(self.allocator, TextureEntry);
        try self.Log("Resources : tryLoad : successfully registered [{s}], with key [{s}]",
            .{TextureEntry.fullPath, TextureEntry.textureKey}, .Log);
    }
};

pub const TextureFile = struct {
    directoryFrom:      std.Io.Dir,
    kind:               std.Io.File.Kind,
    baseName:           []const u8,
    fullPath:           []const u8,

    textureKey:         []const u8,
    texture:            rLib.Texture2D,

    pub fn toString(self: *const TextureFile, Res: *const Resources) []u8 {
        const dirFrom_buf = Res.allocator.alloc(u8, std.fs.max_path_bytes) catch {};
        const dirFrom_len = self.directoryFrom.realPath(Res.ioInstance, dirFrom_buf) catch {};

        const dirFromStr: []const u8 = dirFrom_buf[0..dirFrom_len];
        const kindStr: []const u8 = @tagName(self.kind);

        const str = std.fmt.allocPrint(Res.allocator, 
            \\
            \\ < TextureFile >
            \\     Key : {s}
            \\     
            \\     directoryFrom : {s}
            \\     kind : {s}
            \\     baseName : {s}
            \\     fullPath : {s}
            \\
            \\     texture.Id : {d}
            \\ < ----------- >
            , .{
                self.textureKey,
                dirFromStr,kindStr,
                self.baseName,
                self.fullPath,
                self.texture.id
            }) catch {};

        return str;
    }
};


