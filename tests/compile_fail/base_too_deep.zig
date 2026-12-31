const lacuna = @import("lacuna");

const Functions = struct {
    pub fn fail() error{
        Level0,
        Level1,
        Level2,
        Level3,
        Level4,
        Level5,
        Level6,
        Level7,
        Level8,
        Level9,
    }!void {
        return error.Level9;
    }
};

comptime {
    lacuna.module_export(.{
        .name = "fixture",
        .bases = &.{
            .{ .base = .{ .module = error.Level0 }, .raised = error.Level1 },
            .{ .base = .{ .module = error.Level1 }, .raised = error.Level2 },
            .{ .base = .{ .module = error.Level2 }, .raised = error.Level3 },
            .{ .base = .{ .module = error.Level3 }, .raised = error.Level4 },
            .{ .base = .{ .module = error.Level4 }, .raised = error.Level5 },
            .{ .base = .{ .module = error.Level5 }, .raised = error.Level6 },
            .{ .base = .{ .module = error.Level6 }, .raised = error.Level7 },
            .{ .base = .{ .module = error.Level7 }, .raised = error.Level8 },
            .{ .base = .{ .module = error.Level8 }, .raised = error.Level9 },
        },
        .functions = Functions,
    });
}
