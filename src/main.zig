const std = @import("std");

const resources = @import("resources");
const rlib = @import("raylib");
const logger = @import("logger");

pub fn main(init: std.process.Init) !void {
    rlib.initWindow(400, 400, "Resources Demo");
    defer rlib.closeWindow();
    rlib.setTargetFPS(60);

    var Logger = try logger.Logger.init(
        init.io,
        init.minimal.environ,
        std.Io.Dir.cwd(),
        "A_Latest.log",
        .Overwrite  
    );
    errdefer Logger.end() catch {};

    const Res = try resources.Resources.init(
        init.io,
        std.Io.Dir.cwd(),
        "Resources",
        Logger,
    );
    
    // default sprite MUST be set before any texture get() !!
    try Res.SetDefaultTex("Resources/DefaultSprite.png");
    // traverses the set resource dir to load found .png files (ONLY .png are supported for now)
    try Res.loadTextures();

    try Logger.Log(" < Resources Demo : basic fetch > ", .{}, .Log);
    try Logger.Log("    -> I will try to fetch a valid resource, in our case [wabbit_alpha.png]!", .{}, .Log);
    try Logger.Log("    -> you fetch by just using the filename without extension!", .{}, .Log);
    const got = try Res.getTexture("wabbit_alpha");
    try Logger.Log("    -> I got : BaseName = {s}, path = {s}", .{got.baseName, got.fullPath}, .Log);

    try Logger.Log(" < Resources Demo : nested files > ", .{}, .Log);
    try Logger.Log("    -> I will now try to fetch a file nested in a dir inside a dir!", .{}, .Log);
    try Logger.Log("    -> well be fetching [NextWaveIcon_Base.png] inside Resources/Nested", .{}, .Log);
    try Logger.Log("    -> note: every nested file is keyed as Resources/[Key], so no need to add Resources/ !", .{}, .Log);
    const Nestedgot = try Res.getTexture("Nested/NextWaveIcon_Base");
    try Logger.Log("    -> I got : BaseName = {s}, path = {s}", .{Nestedgot.baseName, Nestedgot.fullPath}, .Log);


    try Logger.Log(" < Resources Demo : fetching unknown key > ", .{}, .Log);
    try Logger.Log("    -> What if you keyed it wrong?", .{}, .Log);
    try Logger.Log("    -> well be fetching [girlfriend.png], which, DOESNT EXIST!", .{}, .Log);
    try Logger.Log("    -> we expect to get the defualt texture instead! (and a warning)", .{}, .Log);
    const doesntExists = try Res.getTexture("girlfriend");
    try Logger.Log("    -> I got : BaseName = {s}, path = {s}", .{doesntExists.baseName, doesntExists.fullPath}, .Log);

    try Logger.end();
}
