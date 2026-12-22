const std = @import("std");
const ui = @import("kumiki");
const Box = ui.layout.Box;
const Constraint = ui.Constraint;
const Extent = ui.Extent;
const Motion = ui.motion.Motion;
const Painter = ui.layout.Painter;
const Runtime = ui.runtime.Runtime;

const part = @import("../shared/part.zig");
const tokens = @import("../design/tokens.zig");

// How far the pointer moves before a press becomes a drag.
pub const slop: f32 = 4;
pub const held_scale: f32 = 0.95;

// Where a drag began, where it ended, and how far it moved, counting from the
// top left corner of the dragged view.
pub const Drag = struct {
    start: ui.Point = .{},
    at: ui.Point = .{},
    delta: ui.Point = .{},
};

const Phase = enum {
    drag,
    idle,
    press,
};

const Locked = struct {
    on: bool,
};

fn Locking(comptime given: anytype) type {
    if (@TypeOf(given) == bool) {
        return struct {
            pub fn ask() Locked {
                return .{ .on = given };
            }
        };
    }

    const params = @typeInfo(@TypeOf(given)).@"fn".param_types;

    return switch (params.len) {
        0 => struct {
            pub fn ask() Locked {
                return .{ .on = given() };
            }
        },
        1 => struct {
            pub fn ask(first: params[0].?) Locked {
                return .{ .on = given(first) };
            }
        },
        2 => struct {
            pub fn ask(first: params[0].?, second: params[1].?) Locked {
                return .{ .on = given(first, second) };
            }
        },
        else => @compileError("a function for .disable takes at most two parameters"),
    };
}

fn factorOf(scale: ui.Scale, size: Extent) f32 {
    const longest = @max(size.width, size.height);
    if (longest <= 0) return scale.by;

    return scale.by * @max(0, 1 - 2 * scale.inset / longest);
}

// Paints the carried view on top of the rest while it is displaced or scaled,
// keeping its layout box and hit target in place so views behind it still get
// hover events during a drag.
const carry_spec = struct {
    pub const Values = struct {
        offset: ui.Point = .{},
        scale: ui.Scale = .{},
    };
    pub const effects = .{
        .offset = ui.blueprint.Change.paint,
        .scale = ui.blueprint.Change.paint,
    };

    pub fn Node(Inner: type) type {
        return struct {
            box: Box = .{},
            values: Values = .{},
            children: struct { Inner },

            const Self = @This();

            pub fn measure(self: *Self, rt: *Runtime, constraint: Constraint) Extent {
                return ui.layout.measure(&self.children[0], rt, constraint);
            }

            pub fn paint(self: *Self, painter: *Painter, at: ui.Point) void {
                const offset = self.values.offset;
                const factor = factorOf(self.values.scale, self.box.size);
                if (offset.x == 0 and offset.y == 0 and factor == 1)
                    return ui.layout.paintInside(self, painter, at);

                painter.later(.{
                    .node = self,
                    .at = at,
                    .draw = draw,
                });
            }

            fn draw(raw: *anyopaque, painter: *Painter, at: ui.Point) void {
                const self: *Self = @ptrCast(@alignCast(raw));
                const moved = at.plus(self.values.offset);
                const size = self.box.size;
                const factor = factorOf(self.values.scale, size);
                if (factor == 1) return ui.layout.paintInside(self, painter, moved);

                painter.canvas.push(.{
                    .scale = factor,
                    .origin = .{
                        .x = moved.x + size.width / 2,
                        .y = moved.y + size.height / 2,
                    },
                });
                ui.layout.paintInside(self, painter, moved);
                painter.canvas.pop();
            }
        };
    }
};

fn hasType(comptime Types: []const type, T: type) bool {
    for (Types) |item|
        if (item == T) return true;

    return false;
}

fn AppendUnique(comptime Types: []const type, T: type) []const type {
    return if (hasType(Types, T)) Types else Types ++ [_]type{T};
}

fn indexOfType(comptime types: anytype, T: type) usize {
    for (0..types.len) |i|
        if (types[i] == T) return i;

    unreachable;
}

fn toTuple(comptime Types: []const type) [Types.len]type {
    var result: [Types.len]type = undefined;
    for (Types, 0..) |T, i| result[i] = T;

    return result;
}

fn ActionAccess(comptime action: anytype, Target: type) type {
    comptime {
        var Reads: []const type = &.{Locked};
        var Writes: []const type = if (Target == void) &.{} else &.{Target.Owner};

        for (ui.state.Params(action), 0..) |Param, i| {
            const Given: type = Param orelse @compileError("a parameter needs a type, not anytype");
            switch (ui.state.classify(Given, Drag, i)) {
                .context, .extra => {},
                .own_read => |T| Reads = AppendUnique(Reads, T),
                .own_write => |T| Writes = AppendUnique(Writes, T),
                .reads => |Wanted| for (0..Wanted.reads.len) |at| {
                    Reads = AppendUnique(Reads, Wanted.reads[at]);
                },
                .writes => |Wanted| for (0..Wanted.writes.len) |at| {
                    Writes = AppendUnique(Writes, Wanted.writes[at]);
                },
            }
        }

        const read_tuple = toTuple(Reads);
        const write_tuple = toTuple(Writes);

        return struct {
            pub const Read: type = ui.Reads(read_tuple);
            pub const Write: type = ui.Writes(write_tuple);
        };
    }
}

fn gatherReads(Wanted: type, read: anytype) Wanted {
    var wanted: Wanted = undefined;
    inline for (0..Wanted.reads.len) |i|
        wanted.pointers[i] = read.get(Wanted.reads[i]);

    return wanted;
}

fn gatherWrites(Wanted: type, write: anytype) Wanted {
    var wanted: Wanted = undefined;
    inline for (0..Wanted.writes.len) |i| {
        const T: type = Wanted.writes[i];
        wanted.pointers[i] = write.get(T);
        wanted.found[i] = write.found[comptime indexOfType(@TypeOf(write).writes, T)];
    }
    wanted.rt = write.rt;

    return wanted;
}

fn invokeAction(
    comptime action: anytype,
    read: anytype,
    write: anytype,
    cx: ui.Context,
    carried: Drag,
) bool {
    var args: std.meta.ArgsTuple(@TypeOf(action)) = undefined;
    inline for (comptime ui.state.Params(action), 0..) |Param, i| {
        args[i] = switch (comptime ui.state.classify(Param.?, Drag, i)) {
            .context => cx,
            .extra => carried,
            .own_read => |T| read.get(T),
            .own_write => |T| write.get(T),
            .reads => |Wanted| gatherReads(Wanted, read),
            .writes => |Wanted| gatherWrites(Wanted, write),
        };
    }

    const result = @call(.auto, action, args);

    return if (@TypeOf(result) == bool) result else false;
}

fn Draggable(
    comptime content: anytype,
    Target: type,
    comptime action: anytype,
    comptime disabled: anytype,
    comptime lifted: ui.Scale,
) type {
    if (Target != void and Target.Value != bool)
        @compileError("drag .bind expects a bool field");

    const Access = ActionAccess(action, Target);
    const EscapeWrite: type = if (Target == void) ui.Writes(.{}) else ui.Writes(.{Target.Owner});

    return struct {
        phase: Phase = .idle,
        start: ui.Point = .{},
        offset: ui.Point = .{},
        // Avoids springing from the old offset when the drop action moves this
        // view to a new slot in the layout.
        snap: bool = false,

        const Self = @This();

        const carried = ui.blueprint.set(
            ui.modifiers.around(
                carry_spec,
                content,
                "offset",
                ui.animate(offsetOf, paceOf),
            ),
            "scale",
            ui.animate(scaleOf, tokens.spring),
        );

        pub const view = ui.provide(
            Locking(disabled).ask,
            carried
                .onPointer(point)
                .onShortcut(.{
                .global,
                .escape,
            }, escape),
        );

        // Runs `to` when a drag is dropped. It may take a `Drag` value and
        // return `true` when the view moved to a new place in the layout.
        pub fn on(_: Self, comptime to: anytype) Draggable(content, Target, to, disabled, lifted) {
            return .{};
        }

        // Keeps the bool field `to` names true while the view is being dragged.
        pub fn bind(_: Self, comptime to: anytype) Draggable(content, @TypeOf(to), action, disabled, lifted) {
            return .{};
        }

        // How the view is scaled while held. `to` is a factor or a `ui.Scale`.
        pub fn scale(_: Self, comptime to: anytype) Draggable(content, Target, action, disabled, ui.blueprint.coerce(ui.Scale, to)) {
            return .{};
        }

        pub fn disable(_: Self, comptime to: anytype) Draggable(content, Target, action, to, lifted) {
            return .{};
        }

        pub fn isDragging(self: *const Self) bool {
            return self.phase == .drag;
        }

        fn offsetOf(self: *const Self) ui.Point {
            return self.offset;
        }

        fn paceOf(self: *const Self) Motion {
            return if (self.phase == .drag or self.snap) .instant else tokens.spring;
        }

        fn scaleOf(self: *const Self) ui.Scale {
            return if (self.phase == .drag) lifted else .{};
        }

        fn setBound(write: anytype, on_drag: bool) void {
            if (comptime Target != void)
                Target.set(write.get(Target.Owner), on_drag);
        }

        fn release(self: *Self, write: anytype) void {
            const was_drag = self.phase == .drag;
            self.phase = .idle;
            self.offset = .{};
            if (was_drag) setBound(write, false);
        }

        fn point(
            self: *Self,
            pointer: ui.input.Pointer,
            read: Access.Read,
            write: Access.Write,
            cx: ui.Context,
        ) bool {
            if (read.get(Locked).on) {
                self.release(write);

                return false;
            }
            if (pointer.button != .left) return false;

            switch (pointer.phase) {
                .down => {
                    self.phase = .press;
                    self.start = pointer.at;

                    // Keep plain clicks reaching handlers inside `content`.
                    return false;
                },
                .move => return self.move(pointer, write),
                .up => {
                    if (self.phase != .drag) {
                        self.phase = .idle;

                        return false;
                    }

                    const dropped: Drag = .{
                        .start = self.start,
                        .at = pointer.at,
                        .delta = pointer.at.minus(self.start),
                    };
                    self.release(write);
                    self.snap = invokeAction(action, read, write, cx, dropped);

                    return true;
                },
                .cancel => {
                    self.release(write);

                    return true;
                },
            }
        }

        fn move(self: *Self, pointer: ui.input.Pointer, write: Access.Write) bool {
            if (self.phase == .press) {
                if (!pointer.down) {
                    self.phase = .idle;

                    return false;
                }

                const delta = pointer.at.minus(self.start);
                if (@max(@abs(delta.x), @abs(delta.y)) < slop) return false;

                self.phase = .drag;
                self.snap = false;
                self.offset = delta;
                setBound(write, true);

                return true;
            }

            if (self.phase != .drag) return false;

            self.offset = pointer.at.minus(self.start);

            return true;
        }

        fn escape(self: *Self, write: EscapeWrite) bool {
            if (self.phase != .drag) return false;

            self.release(write);

            return true;
        }
    };
}

// Wraps `content` so that it can be picked up and dragged with the pointer.
// While held, the view follows the pointer slightly scaled down, then returns
// to its place when dropped or cancelled.
//
// drag(card)
//     .bind(at(App, "carrying"))
//     .on(dropped)
pub fn drag(comptime content: anytype) Draggable(content, void, part.nothing, part.never, .of(held_scale)) {
    return .{};
}
