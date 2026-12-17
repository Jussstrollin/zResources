# Resources

A Raylib resource manager/discoverer/cache for Zig. Point it at a directory,
it walks the tree, loads every `.png` as a texture, and hands them out by
key — including nested paths — with a default-texture fallback for missing
keys.

Exists because every raylib project re-implements "scan folder → load
textures → lookup by name → fallback if missing".

Pretty useless as of now cuz I made it and didnt really have anything to use.
Will improve in the future... probably..

## Usage

```zig
const resources = @import("resources");

const Res = try resources.Resources.init(
    init.io,
    std.Io.Dir.cwd(),
    "Resources",        // root dir to scan
    logger,             // Logger for warnings on missing keys
);

try Res.SetDefaultTex("Resources/DefaultSprite.png");  // required first
try Res.loadTextures();                                // walks + loads .png

const tex = try Res.getTexture("wabbit_alpha");        // by filename, no ext
const tex2 = try Res.getTexture("Nested/NextWaveIcon_Base"); // nested -> dir/key
// unknown key -> returns the default texture + logs a warning
```

`main.zig` demos all three cases: flat key, nested key, missing-key fallback.
