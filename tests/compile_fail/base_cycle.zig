const lacuna = @import("lacuna");

const Functions = struct {
    pub fn fail() error{ First, Second }!void {
        return error.First;
    }
};

comptime {
    lacuna.module_export(.{
        .name = "fixture",
        .bases = &.{
            .{ .base = .{ .module = error.Second }, .raised = error.First },
            .{ .base = .{ .module = error.First }, .raised = error.Second },
        },
        .functions = Functions,
    });
}
