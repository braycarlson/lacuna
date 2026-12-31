const lacuna = @import("lacuna");

const Functions = struct {
    pub fn fail() error{Present}!void {
        return error.Present;
    }
};

comptime {
    lacuna.module_export(.{
        .name = "fixture",
        .bases = &.{
            .{ .base = .{ .builtin = .value_error }, .raised = error.Present },
            .{ .base = .{ .builtin = .type_error }, .raised = error.Present },
        },
        .functions = Functions,
    });
}
