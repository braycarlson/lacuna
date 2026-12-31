const std = @import("std");

const c = @import("c.zig");
const calendar = @import("calendar.zig");
const kind_module = @import("kind.zig");
const python = @import("python.zig");
const value_module = @import("value.zig");
const variant_module = @import("variant.zig");

const assert = std.debug.assert;

const InstanceType = @import("instance.zig").InstanceType;
const VariantType = variant_module.VariantType;
const kind_of = kind_module.kind_of;

pub const Error = error{Raised};

pub fn to_python(
    comptime Binding: type,
    comptime T: type,
    state: *const Binding.State,
    value: *const T,
) Error!*c.PyObject {
    comptime assert(T != type);
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);

    return switch (comptime kind_of(T, Binding.declared)) {
        .array => array_to(Binding, T, state, value),
        .big_integer => big_integer_to(Binding, state, value.*),
        .boolean => c.PyBool_FromLong(@intFromBool(value.*)) orelse error.Raised,
        .buffer, .buffer_mutable => slice_to(Binding, T, state, value.*),
        .buffer_strided => @compileError(
            "lacuna: a strided buffer is returned only from __buffer__",
        ),
        .bytes => octets_to(value.bytes),
        .bytes_owned => octets_to(value.slice()),
        .class_pointer, .class_pointer_mutable => @compileError(
            "lacuna: a class pointer is returned only as the receiver of its own method",
        ),
        .class_extended => class_extended_to(Binding, T.extended_class, state, value),
        .class_value => class_value_to(Binding, T, state, value),
        .complex => c.PyComplex_FromDoubles(value.re, value.im) orelse error.Raised,
        .container => python.reference_new(value.reference.pointer.?),
        .custom => custom_to(T, state.builtins.get(.none), value),
        .date => date_to(Binding, state, value),
        .datetime => datetime_to(Binding, state, value),
        .decimal => decimal_to(Binding, state, value),
        .duration => duration_to(Binding, state, value),
        .enumeration => enumeration_to(Binding, T, state, value.*),
        .float => c.PyFloat_FromDouble(@floatCast(value.*)) orelse error.Raised,
        .fraction => fraction_to(Binding, state, value),
        .ip_address => address_to(Binding, state, value),
        .items => slice_to(Binding, T, state, value.*),
        .integer => integer_object(T, value),
        .list => slice_to(Binding, []const T.Item, state, value.slice()),
        .loop_object => @compileError("lacuna: a lacuna.LoopObject is an argument, not a result"),
        .map => map_to(Binding, T, state, value),
        .none => python.reference_new(state.builtins.get(.none)),
        .object => python.reference_new(value.pointer),
        .optional => optional_to(Binding, T, state, value),
        .path => path_to(Binding, state, value),
        .record => record_to(Binding, T, state, value),
        .reference => python.reference_new(value.pointer orelse state.builtins.get(.none)),
        .set => set_to(Binding, T, state, value),
        .slice => slice_object_to(value),
        .text, .text_terminated => text_to(value.*),
        .text_owned => text_to(value.slice()),
        .time => time_to(Binding, state, value),
        .tuple => tuple_to(Binding, T, state, value),
        .union_class => union_class_to(Binding, T, state, value),
        .uuid => uuid_to(Binding, state, value),
        .variant => variant_to(Binding, T, state, value),
    };
}

fn custom_to(comptime T: type, none: *c.PyObject, value: *const T) Error!*c.PyObject {
    comptime assert(kind_module.custom_is(T));
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);

    if (!@hasDecl(T.python, "to")) {
        @compileError("lacuna: '" ++ @typeName(T) ++ "' converts only from Python; its " ++
            "python declaration has no to");
    }

    const reference = T.python.to(value) catch {
        if (std.debug.runtime_safety) assert(c.PyErr_Occurred() != null);

        return error.Raised;
    };

    return reference.pointer orelse python.reference_new(none);
}

fn slice_object_to(slice: *const value_module.Slice) Error!*c.PyObject {
    assert(slice.step != 0);
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);

    const start = c.PyLong_FromLongLong(slice.start) orelse return error.Raised;
    defer c.Py_DecRef(start);

    const stop = c.PyLong_FromLongLong(slice.stop) orelse return error.Raised;
    defer c.Py_DecRef(stop);

    const step = c.PyLong_FromLongLong(slice.step) orelse return error.Raised;
    defer c.Py_DecRef(step);

    return c.PySlice_New(start, stop, step) orelse error.Raised;
}

pub fn integer_object(comptime T: type, number: *const T) Error!*c.PyObject {
    comptime assert(@typeInfo(T) == .int);
    comptime assert(@typeInfo(T).int.bits <= kind_module.integer_bits_max);

    if (@typeInfo(T).int.bits <= 64) return integer_to(T, number);
    return integer_wide_to(T, number);
}

fn integer_to(comptime T: type, number: *const T) Error!*c.PyObject {
    comptime assert(@sizeOf(T) <= 8);
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);
    assert(@intFromPtr(number) % @alignOf(T) == 0);

    const result = switch (@typeInfo(T).int.signedness) {
        .signed => c.PyLong_FromLongLong(number.*),
        .unsigned => c.PyLong_FromUnsignedLongLong(number.*),
    };

    return result orelse error.Raised;
}

fn octets_to(bytes: []const u8) Error!*c.PyObject {
    assert(bytes.len <= std.math.maxInt(c.Py_ssize_t));
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);

    return c.PyBytes_FromStringAndSize(bytes.ptr, @intCast(bytes.len)) orelse error.Raised;
}

fn text_to(text: []const u8) Error!*c.PyObject {
    assert(text.len <= std.math.maxInt(c.Py_ssize_t));
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);

    return c.PyUnicode_FromStringAndSize(text.ptr, @intCast(text.len)) orelse error.Raised;
}

fn optional_to(
    comptime Binding: type,
    comptime T: type,
    state: *const Binding.State,
    value: *const T,
) Error!*c.PyObject {
    const Child = @typeInfo(T).optional.child;

    comptime assert(@typeInfo(Child) != .optional);
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);

    if (value.*) |*present| return to_python(Binding, Child, state, present);
    return python.reference_new(state.builtins.get(.none));
}

fn decimal_to(
    comptime Binding: type,
    state: *const Binding.State,
    value: *const value_module.Decimal,
) Error!*c.PyObject {
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);
    assert(value.exponent >= std.math.minInt(i32));

    const class = try state.library_get(.decimal);

    var buffer: [64]u8 = undefined;

    const text = std.mem.print(&buffer, "{d}E{d}", .{ value.coefficient, value.exponent }) catch {
        unreachable;
    };

    const spelled = try text_to(text);
    defer c.Py_DecRef(spelled);

    return c.PyObject_CallFunction(class, "O", spelled) orelse error.Raised;
}

fn uuid_to(
    comptime Binding: type,
    state: *const Binding.State,
    value: *const value_module.UUID,
) Error!*c.PyObject {
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);
    assert(value.bytes.len == 16);

    const class = try state.library_get(.uuid);
    const arguments = c.PyTuple_New(0) orelse return error.Raised;
    defer c.Py_DecRef(arguments);

    const bytes = try octets_to(&value.bytes);
    defer c.Py_DecRef(bytes);

    const keywords = c.Py_BuildValue("{s:O}", "bytes", bytes) orelse return error.Raised;
    defer c.Py_DecRef(keywords);

    return c.PyObject_Call(class, arguments, keywords) orelse error.Raised;
}

fn enumeration_to(
    comptime Binding: type,
    comptime T: type,
    state: *const Binding.State,
    value: T,
) Error!*c.PyObject {
    assert(std.enums.tagName(T, value) != null);

    const index = comptime kind_module.enum_index(T, Binding.enums);
    const number = @backingInt(value);

    comptime assert(index < Binding.enums.len);
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);

    const number_object = try integer_object(@TypeOf(number), &number);
    defer c.Py_DecRef(number_object);

    return c.PyObject_CallFunction(state.enum_get(index), "(O)", number_object) orelse error.Raised;
}

fn class_value_to(
    comptime Binding: type,
    comptime T: type,
    state: *const Binding.State,
    value: *const T,
) Error!*c.PyObject {
    const index = comptime kind_module.class_index(T, Binding.classes).?;
    const Instance = InstanceType(T);

    if (Instance.referencing) {
        @compileError("lacuna: the class '" ++ @typeName(T) ++
            "' owns Python references, so it is never returned by value");
    }

    if (Instance.base) |Base| {
        @compileError("lacuna: the class '" ++ @typeName(T) ++ "' extends '" ++
            @typeName(Base) ++ "', so it is returned as lacuna.ExtendedType(" ++
            @typeName(T) ++ ") with its base");
    }

    comptime assert(index < Binding.classes.len);
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);

    const allocation = try Instance.allocate(state.class_get(index));

    allocation.storage.value = value.*;
    allocation.storage.initialized = true;

    assert(Instance.data_of(allocation.object) == &allocation.storage.value);

    return allocation.object;
}

fn class_extended_to(
    comptime Binding: type,
    comptime Class: type,
    state: *const Binding.State,
    value: *const InstanceType(Class).Extended,
) Error!*c.PyObject {
    const index = comptime kind_module.class_index(Class, Binding.classes).?;
    const Instance = InstanceType(Class);

    if (Instance.referencing) {
        @compileError("lacuna: the class '" ++ @typeName(Class) ++
            "' owns Python references, so it is never returned by value");
    }

    comptime assert(Instance.base != null);
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);

    const allocation = try Instance.allocate(state.class_get(index));

    Instance.store(allocation, value);

    assert(Instance.data_of(allocation.object) == &allocation.storage.value);

    return allocation.object;
}

fn slice_to(
    comptime Binding: type,
    comptime T: type,
    state: *const Binding.State,
    items: T,
) Error!*c.PyObject {
    const Item = @typeInfo(T).pointer.child;

    assert(items.len <= std.math.maxInt(c.Py_ssize_t));
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);

    const list = c.PyList_New(@intCast(items.len)) orelse return error.Raised;
    errdefer c.Py_DecRef(list);

    for (items, 0..) |*item, index| {
        const element = try to_python(Binding, Item, state, item);
        const status = c.PyList_SetItem(list, @intCast(index), element);

        assert(status == 0);
    }

    return list;
}

fn array_to(
    comptime Binding: type,
    comptime T: type,
    state: *const Binding.State,
    value: *const T,
) Error!*c.PyObject {
    const array = @typeInfo(T).array;

    comptime assert(array.len <= std.math.maxInt(u32));
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);

    const tuple = c.PyTuple_New(array.len) orelse return error.Raised;
    errdefer c.Py_DecRef(tuple);

    for (value, 0..) |*item, index| {
        const element = try to_python(Binding, array.child, state, item);
        const status = c.PyTuple_SetItem(tuple, @intCast(index), element);

        assert(status == 0);
    }

    return tuple;
}

fn tuple_to(
    comptime Binding: type,
    comptime T: type,
    state: *const Binding.State,
    value: *const T,
) Error!*c.PyObject {
    const structure = @typeInfo(T).@"struct";

    comptime assert(structure.is_tuple);
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);

    const tuple = c.PyTuple_New(structure.field_names.len) orelse return error.Raised;
    errdefer c.Py_DecRef(tuple);

    inline for (structure.field_names, structure.field_types, 0..) |name, Field, index| {
        const element = try to_python(Binding, Field, state, &@field(value, name));
        const status = c.PyTuple_SetItem(tuple, index, element);

        assert(status == 0);
    }

    return tuple;
}

pub fn record_fields(
    comptime Binding: type,
    comptime T: type,
    state: *const Binding.State,
    value: *const T,
) Error!*c.PyObject {
    comptime assert(@typeInfo(T) == .@"struct");
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);

    return record_to(Binding, T, state, value);
}

fn record_to(
    comptime Binding: type,
    comptime T: type,
    state: *const Binding.State,
    value: *const T,
) Error!*c.PyObject {
    const structure = @typeInfo(T).@"struct";

    comptime assert(!structure.is_tuple);
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);

    const dictionary = c.PyDict_New() orelse return error.Raised;
    errdefer c.Py_DecRef(dictionary);

    inline for (structure.field_names, structure.field_types) |name, Field| {
        const element = try to_python(Binding, Field, state, &@field(value, name));
        defer c.Py_DecRef(element);

        if (c.PyDict_SetItemString(dictionary, name, element) != 0) return error.Raised;
    }

    return dictionary;
}

fn big_integer_to(
    comptime Binding: type,
    state: *const Binding.State,
    number: std.math.big.int.Const,
) Error!*c.PyObject {
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);
    assert(number.limbs.len > 0);

    const Limb = std.math.big.Limb;

    if (number.bitCountAbs() > kind_module.big_integer_bits_max) {
        const message = std.fmt.comptimePrint("a result must hold at most {d} bits", .{
            kind_module.big_integer_bits_max,
        });

        c.PyErr_SetString(state.builtins.get(.overflow_error), message);

        return error.Raised;
    }

    const byte_count = number.limbs.len * @sizeOf(Limb);

    const encoded = c.PyBytes_FromStringAndSize(null, @intCast(byte_count)) orelse {
        return error.Raised;
    };

    defer c.Py_DecRef(encoded);

    const buffer = c.PyBytes_AsString(encoded) orelse return error.Raised;

    for (number.limbs, 0..) |limb, index| {
        std.mem.writeInt(Limb, buffer[index * @sizeOf(Limb) ..][0..@sizeOf(Limb)], limb, .little);
    }

    const class = python.builtin_new("int") orelse return error.Raised;
    defer c.Py_DecRef(class);

    const method = python.attribute_get(class, "from_bytes") orelse return error.Raised;
    defer c.Py_DecRef(method);

    const magnitude = c.PyObject_CallFunction(method, "Os", encoded, "little") orelse {
        return error.Raised;
    };

    if (number.positive) return magnitude;
    if (number.eqlZero()) return magnitude;

    defer c.Py_DecRef(magnitude);

    return c.PyNumber_Negative(magnitude) orelse error.Raised;
}

pub fn integer_wide_to(comptime T: type, number: *const T) Error!*c.PyObject {
    const integer = @typeInfo(T).int;
    const chunk_count = comptime @divFloor(integer.bits + 63, 64);
    const Wide = @Int(integer.signedness, chunk_count * 64);
    const Unsigned = @Int(.unsigned, chunk_count * 64);

    comptime assert(integer.bits > 64);
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);

    const wide: Wide = number.*;
    const bits: Unsigned = @bitCast(wide);
    const top_shift = 64 * (chunk_count - 1);
    const shift = c.PyLong_FromLongLong(64) orelse return error.Raised;
    defer c.Py_DecRef(shift);

    var result = switch (integer.signedness) {
        .signed => c.PyLong_FromLongLong(@truncate(wide >> top_shift)),
        .unsigned => c.PyLong_FromUnsignedLongLong(@truncate(bits >> top_shift)),
    } orelse return error.Raised;

    for (0..chunk_count - 1) |step| {
        const chunk = chunk_count - 2 - step;
        const part: u64 = @truncate(bits >> @intCast(64 * chunk));
        const shifted = c.PyNumber_Lshift(result, shift);

        c.Py_DecRef(result);

        const moved = shifted orelse return error.Raised;

        const low = c.PyLong_FromUnsignedLongLong(part) orelse {
            c.Py_DecRef(moved);

            return error.Raised;
        };

        const joined = c.PyNumber_Or(moved, low);

        c.Py_DecRef(moved);
        c.Py_DecRef(low);
        result = joined orelse return error.Raised;
    }

    return result;
}

fn call_with(class: *c.PyObject, items: anytype) Error!*c.PyObject {
    comptime assert(@typeInfo(@TypeOf(items)).@"struct".is_tuple);
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);

    return call_folded(class, items, 0);
}

fn call_folded(class: *c.PyObject, items: anytype, fold: u1) Error!*c.PyObject {
    comptime assert(@typeInfo(@TypeOf(items)).@"struct".is_tuple);
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);

    const Items = @TypeOf(items);
    const count = @typeInfo(Items).@"struct".field_names.len;
    const tuple = c.PyTuple_New(count) orelse return error.Raised;
    defer c.Py_DecRef(tuple);

    inline for (@typeInfo(Items).@"struct".field_names, 0..) |name, index| {
        const Item = @FieldType(Items, name);

        const element: ?*c.PyObject = if (Item == *c.PyObject)
            python.reference_new(@field(items, name))
        else
            c.PyLong_FromLongLong(@field(items, name));

        const status = c.PyTuple_SetItem(tuple, index, element orelse return error.Raised);

        assert(status == 0);
    }

    if (fold == 0) return c.PyObject_CallObject(class, tuple) orelse error.Raised;

    const keywords = try fold_keywords();
    defer c.Py_DecRef(keywords);

    return c.PyObject_Call(class, tuple, keywords) orelse error.Raised;
}

fn fold_keywords() Error!*c.PyObject {
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);

    const keywords = c.PyDict_New() orelse return error.Raised;
    errdefer c.Py_DecRef(keywords);

    const one = c.PyLong_FromLongLong(1) orelse return error.Raised;
    defer c.Py_DecRef(one);

    if (c.PyDict_SetItemString(keywords, "fold", one) != 0) return error.Raised;

    assert(c.PyDict_Size(keywords) == 1);

    return keywords;
}

fn date_to(
    comptime Binding: type,
    state: *const Binding.State,
    date: *const calendar.Date,
) Error!*c.PyObject {
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);
    assert(@intFromPtr(date) % @alignOf(calendar.Date) == 0);

    const class = try state.library_get(.date);
    return call_with(class, .{ date.year, date.month, date.day });
}

fn time_to(
    comptime Binding: type,
    state: *const Binding.State,
    time: *const calendar.Time,
) Error!*c.PyObject {
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);
    assert(@intFromPtr(time) % @alignOf(calendar.Time) == 0);

    const class = try state.library_get(.time);
    const clock = .{ time.hour, time.minute, time.second, time.microsecond };

    return call_folded(class, clock, time.fold);
}

fn datetime_to(
    comptime Binding: type,
    state: *const Binding.State,
    moment: *const calendar.DateTime,
) Error!*c.PyObject {
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);
    assert(@intFromPtr(moment) % @alignOf(calendar.DateTime) == 0);

    const class = try state.library_get(.datetime);
    const date = moment.date;
    const time = moment.time;

    if (moment.zone_name) |*zone_name| return datetime_zoned_to(Binding, state, moment, zone_name);

    const naive = .{
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
        time.second,
        time.microsecond,
    };

    const offset_seconds = moment.offset_seconds orelse return call_folded(class, naive, time.fold);

    const delta_class = try state.library_get(.timedelta);
    const zone_class = try state.library_get(.timezone);
    const delta = try call_with(delta_class, .{ 0, offset_seconds });
    defer c.Py_DecRef(delta);

    const zone = try call_with(zone_class, .{delta});
    defer c.Py_DecRef(zone);

    const aware = .{
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
        time.second,
        time.microsecond,
        zone,
    };

    return call_folded(class, aware, time.fold);
}

fn fraction_to(
    comptime Binding: type,
    state: *const Binding.State,
    fraction: *const value_module.Fraction,
) Error!*c.PyObject {
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);
    assert(fraction.denominator != 0);

    const class = try state.library_get(.fraction);
    const numerator = try integer_wide_to(i256, &fraction.numerator);
    defer c.Py_DecRef(numerator);

    const denominator = try integer_wide_to(i256, &fraction.denominator);
    defer c.Py_DecRef(denominator);

    return c.PyObject_CallFunction(class, "OO", numerator, denominator) orelse error.Raised;
}

fn address_to(
    comptime Binding: type,
    state: *const Binding.State,
    address: *const value_module.IPAddress,
) Error!*c.PyObject {
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);
    assert(@intFromPtr(address) % @alignOf(value_module.IPAddress) == 0);

    const item: @import("state.zig").Library.Item = switch (address.*) {
        .v4 => .address_v4,
        .v6 => .address_v6,
    };

    const class = try state.library_get(item);

    const packed_bytes: []const u8 = switch (address.*) {
        .v4 => |*bytes| bytes,
        .v6 => |*bytes| bytes,
    };

    const bytes = try octets_to(packed_bytes);
    defer c.Py_DecRef(bytes);

    return c.PyObject_CallFunction(class, "O", bytes) orelse error.Raised;
}

fn datetime_zoned_to(
    comptime Binding: type,
    state: *const Binding.State,
    moment: *const calendar.DateTime,
    zone_name: *const calendar.DateTime.ZoneName,
) Error!*c.PyObject {
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);
    assert(zone_name.length > 0);

    const class = try state.library_get(.datetime);
    const zone_class = try state.library_get(.zone);
    const key = try text_to(zone_name.slice());
    defer c.Py_DecRef(key);

    const zone = c.PyObject_CallFunction(zone_class, "O", key) orelse return error.Raised;
    defer c.Py_DecRef(zone);

    const date = moment.date;
    const time = moment.time;

    const aware = .{
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
        time.second,
        time.microsecond,
        zone,
    };

    return call_folded(class, aware, time.fold);
}

fn duration_to(
    comptime Binding: type,
    state: *const Binding.State,
    duration: *const calendar.Duration,
) Error!*c.PyObject {
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);
    assert(@intFromPtr(duration) % @alignOf(calendar.Duration) == 0);

    const class = try state.library_get(.timedelta);
    const parts = calendar.parts_of(duration);

    return call_with(class, .{ parts.days, parts.seconds, parts.microseconds });
}

fn path_to(
    comptime Binding: type,
    state: *const Binding.State,
    path: *const value_module.Path,
) Error!*c.PyObject {
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);
    assert(path.bytes.len <= std.math.maxInt(c.Py_ssize_t));

    const class = try state.library_get(.path);
    const size: c.Py_ssize_t = @intCast(path.bytes.len);

    const text = c.PyUnicode_DecodeFSDefaultAndSize(path.bytes.ptr, size) orelse {
        return error.Raised;
    };

    defer c.Py_DecRef(text);

    return call_with(class, .{text});
}

fn set_to(
    comptime Binding: type,
    comptime T: type,
    state: *const Binding.State,
    set: *const T,
) Error!*c.PyObject {
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);
    assert(set.slice().len <= T.capacity_max);

    const result = c.PySet_New(null) orelse return error.Raised;
    errdefer c.Py_DecRef(result);

    for (set.slice()) |*item| {
        const element = try to_python(Binding, T.Item, state, item);
        defer c.Py_DecRef(element);

        if (c.PySet_Add(result, element) != 0) return error.Raised;
    }

    if (!T.frozen) return result;

    const frozen = c.PyFrozenSet_New(result) orelse return error.Raised;

    c.Py_DecRef(result);

    return frozen;
}

fn map_to(
    comptime Binding: type,
    comptime T: type,
    state: *const Binding.State,
    map: *const T,
) Error!*c.PyObject {
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);
    assert(map.slice().len <= T.capacity_max);

    const result = c.PyDict_New() orelse return error.Raised;
    errdefer c.Py_DecRef(result);

    for (map.slice()) |*entry| try entry_set(Binding, T, state, result, entry);

    return result;
}

fn entry_set(
    comptime Binding: type,
    comptime T: type,
    state: *const Binding.State,
    dictionary: *c.PyObject,
    entry: *const T.Entry,
) Error!void {
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);
    assert(@intFromPtr(dictionary) % @alignOf(*c.PyObject) == 0);

    const key = try to_python(Binding, T.Key, state, &entry.key);
    defer c.Py_DecRef(key);

    const item = try to_python(Binding, T.Value, state, &entry.value);
    defer c.Py_DecRef(item);

    if (c.PyDict_SetItem(dictionary, key, item) != 0) return error.Raised;
}

fn union_class_to(
    comptime Binding: type,
    comptime T: type,
    state: *const Binding.State,
    value: *const T,
) Error!*c.PyObject {
    const index = comptime kind_module.class_index(T, Binding.unions).?;
    const first = comptime variant_module.slot_first(Binding.unions, index);
    const Variant = VariantType(Binding, T);

    comptime assert(index < Binding.unions.len);
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);

    inline for (@typeInfo(T).@"union".field_names, 0..) |tag, tag_index| {
        if (std.meta.activeTag(value.*) == @field(std.meta.Tag(T), tag)) {
            const class = state.variant_get(first + 1 + tag_index);

            return Variant.allocate(class, value) orelse error.Raised;
        }
    }

    unreachable;
}

fn variant_to(
    comptime Binding: type,
    comptime T: type,
    state: *const Binding.State,
    variant: *const T,
) Error!*c.PyObject {
    comptime assert(@typeInfo(T).@"union".tag_type != null);
    if (std.debug.runtime_safety) assert(c.PyErr_Occurred() == null);

    switch (variant.*) {
        inline else => |*payload| {
            const Payload = @TypeOf(payload.*);
            if (Payload == void) return python.reference_new(state.builtins.get(.none));
            return to_python(Binding, Payload, state, payload);
        },
    }
}
