const std = @import("std");

const registry = @import("registry.zig");

const assert = std.debug.assert;

const Module = registry.Module;
const Object = @import("value.zig").Object;
const TypeObject = @import("value.zig").TypeObject;

const Counter = struct {
    count: u32,
    window: Window,

    pub const doc = "Counts up.";
    pub const fields = .{ .count = .read_write };

    pub fn init(counter: *Counter, arguments: struct { start: u32 = 0 }) void {
        assert(arguments.start < std.math.maxInt(u32));

        counter.* = .{
            .count = arguments.start,
            .window = .{ .start = arguments.start, .stop = arguments.start },
        };

        assert(counter.window.start == counter.count);
    }

    pub fn step(counter: *Counter) *Counter {
        assert(counter.count < std.math.maxInt(u32));

        counter.count += 1;
        counter.window.stop = @max(counter.window.stop, counter.count);

        assert(counter.window.stop >= counter.count);

        return counter;
    }

    pub fn __contains__(counter: *const Counter, arguments: struct { value: u32 }) bool {
        return arguments.value < counter.count;
    }
};

const Point = struct {
    horizontal: f64,
    vertical: f64,
};

const Window = struct {
    start: u32,
    stop: u32,
};

const Functions = struct {
    pub const docs = .{ .distance = "The distance between two points." };

    pub fn distance(arguments: *const struct { left: Point, right: Point }) f64 {
        const horizontal = arguments.left.horizontal - arguments.right.horizontal;
        const vertical = arguments.left.vertical - arguments.right.vertical;
        const result = std.math.hypot(horizontal, vertical);

        assert(std.math.isNan(result) or result >= 0);

        return result;
    }

    pub fn origin() Point {
        return .{ .horizontal = 0, .vertical = 0 };
    }

    pub fn scale(
        arguments: *const struct { factor: f64 = 2.0, label: ?[]const u8 = null },
    ) error{Negative}!void {
        if (arguments.label) |label| assert(std.unicode.utf8ValidateSlice(label));

        if (arguments.factor < 0) return error.Negative;
    }
};

const Legacy = struct {
    pub const deprecated = .{ .reset = "use clear instead" };

    pub fn reset() void {}
};

const Gauge = struct {
    level: u32,

    pub const deprecated = .{ .zero = "use empty instead" };

    pub fn zero(gauge: *Gauge) void {
        assert(gauge.level <= std.math.maxInt(u32));

        gauge.level = 0;

        assert(gauge.level == 0);
    }
};

const Catalog = struct {
    pub const extends = @import("native.zig").Native.type;
    pub const subclassable = true;

    pub fn describe(class: TypeObject) bool {
        assert(!class.object.none());

        return class.object.none();
    }

    pub fn __contains__(class: TypeObject, arguments: struct { value: u32 }) bool {
        assert(!class.object.none());

        return arguments.value == 0;
    }
};

const Palette = struct {
    shade: u8,

    pub const metaclass = Catalog;
};

const Plugin = struct {
    level: u8,

    pub const metaclass = "registry.meta.Registered";
};

const Coroutines = struct {
    pub const coroutines = .{.fetch};

    pub fn fetch(arguments: struct { count: u32 }) u32 {
        return arguments.count;
    }
};

const Constants = struct {
    pub const count_max = 64;
    pub const version = "1.0";
};

pub const Passing = enum {
    pointer,
    value,
};

fn PassedType(comptime Arguments: type, comptime passing: Passing) type {
    return switch (passing) {
        .pointer => *const Arguments,
        .value => Arguments,
    };
}

fn TallyType(comptime passing: Passing) type {
    const Advance = struct { by: u32, times: u32 = 1 };
    const Call = struct { value: u32, label: ?[]const u8 = null };
    const Get = struct { instance: ?Object, owner: ?Object };
    const Init = struct { start: u32 = 0 };
    const Within = struct { value: u32 };

    return struct {
        count: u32,

        const Tally = @This();
        const Operand = struct { other: *const Tally };

        pub const python_name = "Tally";

        pub fn init(tally: *Tally, arguments: PassedType(Init, passing)) void {
            tally.count = arguments.start;
        }

        pub fn advance(tally: *Tally, arguments: PassedType(Advance, passing)) u32 {
            tally.count +|= arguments.by *| arguments.times;

            return tally.count;
        }

        pub fn __add__(tally: *const Tally, arguments: PassedType(Operand, passing)) u32 {
            return tally.count +| arguments.other.count;
        }

        pub fn __call__(tally: *const Tally, arguments: PassedType(Call, passing)) u32 {
            return tally.count +| arguments.value;
        }

        pub fn __contains__(tally: *const Tally, arguments: PassedType(Within, passing)) bool {
            return arguments.value < tally.count;
        }

        pub fn __get__(tally: *const Tally, arguments: PassedType(Get, passing)) u32 {
            return if (arguments.instance == null) 0 else tally.count;
        }
    };
}

fn FunctionsType(comptime passing: Passing) type {
    const Distance = struct { left: Point, right: Point };

    return struct {
        pub fn distance(arguments: PassedType(Distance, passing)) f64 {
            const horizontal = arguments.left.horizontal - arguments.right.horizontal;
            const vertical = arguments.left.vertical - arguments.right.vertical;

            return std.math.hypot(horizontal, vertical);
        }
    };
}

pub fn module_passing(comptime passing: Passing) Module {
    return .{
        .name = "passing",
        .classes = &.{TallyType(passing)},
        .functions = FunctionsType(passing),
    };
}

pub const module: Module = .{
    .name = "sample",
    .classes = &.{Counter},
    .constants = Constants,
    .functions = Functions,
};

pub const module_without_constants: Module = .{
    .name = "sample",
    .classes = &.{Counter},
    .functions = Functions,
};

pub const module_deprecated: Module = .{
    .name = "legacy",
    .classes = &.{Gauge},
    .functions = Legacy,
};

pub const module_metaclass: Module = .{
    .name = "catalog",
    .classes = &.{ Catalog, Palette, Plugin },
    .functions = Coroutines,
};
