const lacuna = @import("lacuna");

const Functions = struct {
    pub fn fail() error{Child}!void {
        return error.Child;
    }
};

comptime {
    lacuna.module_export(.{
        .name = "fixture",
        .bases = &.{.{ .base = .{ .module = error.Missing }, .raised = error.Child }},
        .functions = Functions,
    });
}
