const ui = @import("kumiki");
const Box = ui.layout.Box;
const Change = ui.blueprint.Change;
const Color = ui.gfx.Color;
const Runtime = ui.runtime.Runtime;
const Set = ui.blueprint.Set;
const std = @import("std");

const line_zig = @import("line.zig");
const Range = @import("Editor.zig").Range;
const tokens = @import("../design/tokens.zig");
const fonts = tokens.fonts;
const Role = tokens.Role;

pub const caret_width: f32 = 1.5;
// What a line is wide where nothing gives it a width.
const natural_width: f32 = 240;

// What a field shows: its text, and where the caret and the selection are,
// as byte positions in it.
pub const Look = struct {
    text: []const u8 = "",
    placeholder: []const u8 = "",
    selection: Range = .{
        .start = 0,
        .end = 0,
    },
    caret: usize = 0,
    // What the input method is composing, within the text.
    composing: ?Range = null,
    // How far the text is moved to the left, to keep the caret in sight.
    scroll: f32 = 0,
    focused: bool = false,
    ink: Color = .black,
    hint: Color = .black,
    mark: Color = .transparent,
};

pub const height = Role.body.lineHeight();

// The text laid out as a field lays it out. Destroy it with `rt.texts`.
pub fn shape(rt: *Runtime, text: []const u8) ?*ui.gfx.TextLayout {
    const texts = rt.texts orelse return null;
    var found: [2]ui.gfx.Font = undefined;
    var count: usize = 0;
    for ([_]?ui.gfx.Font{
        rt.font(fonts.regular),
        rt.fontNamed(fonts.regular_fallback),
    }) |font| {
        found[count] = font orelse continue;
        count += 1;
    }

    return texts.create(text, .{
        .fonts = found[0..count],
        .size = Role.body.size(),
        .line_height = height,
        .tracking = tokens.tracking * Role.body.size(),
    }, rt.scale) catch null;
}

// Where the caret stands before the byte at `index` of the text of `laid`.
pub fn xOf(laid: ?*ui.gfx.TextLayout, index: usize) f32 {
    const layout = laid orelse return 0;
    if (index == 0 or layout.stops.len == 0) return 0;

    return layout.caret(index).x;
}

pub const Values = struct { look: Look = .{} };

pub const Node = struct {
    box: Box = .{},
    values: Values = .{},
    children: ui.blueprint.None = .{},
    // The text and the placeholder, one after the other.
    owned: std.ArrayList(u8) = .empty,
    laid: ?*ui.gfx.TextLayout = null,
    hint: ?*ui.gfx.TextLayout = null,
    generation: u32 = 0,
    stale: bool = true,

    pub fn assign(self: *Node, rt: *Runtime, comptime name: []const u8, next: Look) void {
        comptime std.debug.assert(std.mem.eql(u8, name, "look"));

        const before = self.values.look;
        if (!std.mem.eql(u8, before.text, next.text) or !std.mem.eql(u8, before.placeholder, next.placeholder))
            self.stale = true;

        var kept = next;
        self.owned.clearRetainingCapacity();
        self.owned.appendSlice(rt.allocator, next.text) catch {
            // The line stays empty when there is no memory for it.
        };
        self.owned.appendSlice(rt.allocator, next.placeholder) catch {
            // Then the placeholder is left out too.
        };
        const whole = self.owned.items.len == next.text.len + next.placeholder.len;
        kept.text = if (whole) self.owned.items[0..next.text.len] else "";
        kept.placeholder = if (whole) self.owned.items[next.text.len..] else "";
        self.values.look = kept;
    }

    pub fn measure(_: *Node, _: *Runtime, constraint: ui.Constraint) ui.Extent {
        const widest = constraint.max.width;

        return constraint.constrain(.{
            .width = if (std.math.isInf(widest)) natural_width else widest,
            .height = height,
        });
    }

    fn release(self: *Node, rt: *Runtime) void {
        const texts = rt.texts orelse return;
        if (self.laid) |laid| texts.destroy(laid);
        if (self.hint) |hint| texts.destroy(hint);
        self.laid = null;
        self.hint = null;
    }

    fn refresh(self: *Node, rt: *Runtime) void {
        if (!self.stale and self.generation == rt.generation) return;

        self.release(rt);
        self.stale = false;
        self.generation = rt.generation;
        const look = self.values.look;
        if (look.text.len > 0) self.laid = shape(rt, look.text);
        if (look.placeholder.len > 0) self.hint = shape(rt, look.placeholder);
    }

    pub fn paint(self: *Node, painter: *ui.layout.Painter, at: ui.Point) void {
        self.refresh(painter.rt);

        const look = self.values.look;
        const canvas = painter.canvas;
        const size = self.box.size;
        canvas.push(.{ .clip = .{
            .x = at.x,
            .y = at.y,
            .width = size.width,
            .height = size.height,
        } });
        defer canvas.pop();

        const left = at.x - look.scroll;
        const top = at.y + (size.height - height) / 2;
        const selection = look.selection;
        if (!selection.isEmpty()) {
            const start = xOf(self.laid, selection.start);
            canvas.rect(.{
                .x = left + start,
                .y = top,
                .width = xOf(self.laid, selection.end) - start,
                .height = height,
                .color = look.mark,
            });
        }

        if (look.text.len > 0) {
            if (self.laid) |laid| {
                canvas.text(.{
                    .x = left,
                    .y = top,
                    .layout = laid,
                    .color = look.ink,
                });
            }
        } else if (self.hint) |hint| {
            canvas.text(.{
                .x = left,
                .y = top,
                .layout = hint,
                .color = look.hint,
            });
        }

        if (look.composing) |composing| {
            const start = xOf(self.laid, composing.start);
            canvas.rect(.{
                .x = left + start,
                .y = top + height - tokens.line,
                .width = xOf(self.laid, composing.end) - start,
                .height = tokens.line,
                .color = look.ink,
            });
        }

        if (!look.focused) return;

        const caret: ui.Bounds = .{
            .x = left + xOf(self.laid, look.caret),
            .y = top,
            .width = caret_width,
            .height = height,
        };
        canvas.rect(.{
            .x = caret.x,
            .y = caret.y,
            .width = caret.width,
            .height = caret.height,
            .color = look.ink,
        });
        painter.rt.caret = caret;
    }

    pub fn deinit(self: *Node, rt: *Runtime) void {
        self.release(rt);
        self.owned.deinit(rt.allocator);
    }
};

pub fn Line(Marks: type) type {
    return struct {
        values: line_zig.Values = .{},
        children: ui.blueprint.None = .{},

        const Self = @This();

        pub const kind: ui.blueprint.Kind = .view;
        pub const Values = line_zig.Values;
        pub const Bound: type = Marks;
        pub const effects = .{ .look = Change.paint };
        pub const Node = line_zig.Node;

        pub fn Rebind(Next: type) type {
            return Line(Next);
        }

        pub const frame = ui.modifiers.frame;
        pub const padding = ui.modifiers.padding;
    };
}

// `lookOf` returns the `Look` of the line.
pub fn line(comptime lookOf: anytype) Set(Line(ui.blueprint.Unbound(Values)), @TypeOf(.{lookOf}), "look") {
    return ui.blueprint.set(Line(ui.blueprint.Unbound(Values)){}, "look", lookOf);
}
