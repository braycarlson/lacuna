const lacuna = @import("lacuna");

const Functions = struct {
    pub fn echo(value: *const u32) u32 {
        return value.*;
    }
};

comptime {
    lacuna.module_export(.{ .name = "fixture", .functions = Functions });
}
