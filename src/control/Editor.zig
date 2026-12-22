const std = @import("std");

// The text of a field of one line, with its selection and the steps that
// can be undone. Positions count bytes and stand between the characters as
// one sees them. It holds no memory of its own, so it is copied as a value
// and needs no deinit.
const Editor = @This();

// The longest text, in bytes.
pub const capacity = 4096;
const max_steps = 100;
// What the steps hold together, in bytes.
const journal_capacity = 2 * capacity;

pub const Range = struct {
    start: usize,
    end: usize,

    pub fn isEmpty(self: Range) bool {
        return self.start == self.end;
    }
};

pub const Direction = enum {
    backward,
    forward,
};

pub const Unit = enum {
    character,
    whole,
    word,
};

const Kind = enum {
    deleting,
    erasing,
    other,
    typing,
};

// At `at`, `removed` gave way to `inserted`. Their bytes follow each other
// from `from` in the journal. `anchor` and `caret` are the selection before
// the step, which undoing it brings back.
const Step = struct {
    at: usize,
    removed: usize,
    inserted: usize,
    from: usize,
    anchor: usize,
    caret: usize,
    kind: Kind,

    fn end(self: Step) usize {
        return self.from + self.removed + self.inserted;
    }
};

bytes: [capacity]u8 = undefined,
len: usize = 0,
// The selection lies between the two, and is empty where they meet.
anchor: usize = 0,
caret: usize = 0,
steps: [max_steps]Step = undefined,
step_count: usize = 0,
// How many of the steps are in the text. Those after them were undone.
done: usize = 0,
journal: [journal_capacity]u8 = undefined,
// Whether the next edit of the same kind joins the last step.
joining: bool = false,
// Counts every change of the text or the selection.
version: u32 = 0,

pub fn text(self: *const Editor) []const u8 {
    return self.bytes[0..self.len];
}

pub fn selection(self: *const Editor) Range {
    return .{
        .start = @min(self.anchor, self.caret),
        .end = @max(self.anchor, self.caret),
    };
}

pub fn selected(self: *const Editor) []const u8 {
    const range = self.selection();

    return self.text()[range.start..range.end];
}

// Puts `value` in place of the text, with the caret at its end. What was
// done before can no longer be undone.
pub fn set(self: *Editor, value: []const u8) void {
    self.len = clean(value, &self.bytes);
    self.anchor = self.len;
    self.caret = self.len;
    self.step_count = 0;
    self.done = 0;
    self.joining = false;
    self.version +%= 1;
}

// Puts `value` in place of the selection. A line break becomes a space, and
// what does not fit is left out.
pub fn insert(self: *Editor, value: []const u8) void {
    self.put(value, if (self.selection().isEmpty()) .typing else .other);
}

// Inserts `value` as a step of its own, as a paste does.
pub fn paste(self: *Editor, value: []const u8) void {
    self.put(value, .other);
}

fn put(self: *Editor, value: []const u8, kind: Kind) void {
    const range = self.selection();
    var cleaned: [capacity]u8 = undefined;
    const room = capacity - (self.len - (range.end - range.start));
    const count = clean(value, cleaned[0..room]);
    if (count == 0 and range.isEmpty()) return;

    self.replace(range, cleaned[0..count], kind);
}

pub fn erase(self: *Editor, toward: Direction, unit: Unit) void {
    const range = self.selection();
    if (!range.isEmpty()) return self.replace(range, "", .other);

    const reached = self.reach(toward, unit);
    if (reached == self.caret) return;

    self.replace(.{
        .start = @min(reached, self.caret),
        .end = @max(reached, self.caret),
    }, "", if (toward == .backward) .erasing else .deleting);
}

// `extend` keeps the anchor where it is, to select.
pub fn move(self: *Editor, toward: Direction, unit: Unit, extend: bool) void {
    const range = self.selection();
    const collapses = !extend and !range.isEmpty() and unit == .character;
    const to = if (collapses)
        if (toward == .backward) range.start else range.end
    else
        self.reach(toward, unit);

    self.select(if (extend) self.anchor else to, to);
}

pub fn selectAll(self: *Editor) void {
    self.select(0, self.len);
}

// Places the caret at `at`, or stretches the selection to it.
pub fn place(self: *Editor, at: usize, extend: bool) void {
    const to = self.boundaryAt(at);
    self.select(if (extend) self.anchor else to, to);
}

pub fn select(self: *Editor, anchor: usize, caret: usize) void {
    const next_anchor = @min(anchor, self.len);
    const next_caret = @min(caret, self.len);
    self.joining = false;
    if (next_anchor == self.anchor and next_caret == self.caret) return;

    self.anchor = next_anchor;
    self.caret = next_caret;
    self.version +%= 1;
}

// The word that the character after `at` belongs to, or the spaces.
pub fn wordAt(self: *const Editor, at: usize) Range {
    const content = self.text();
    if (content.len == 0) return .{
        .start = 0,
        .end = 0,
    };

    const start = self.boundaryAt(at);
    const inside = if (start == content.len) previous(content, start) else start;
    const class = classAt(content, inside);

    var first = inside;
    while (first > 0) {
        const before = previous(content, first);
        if (classAt(content, before) != class) break;
        first = before;
    }

    var last = next(content, inside);
    while (last < content.len and classAt(content, last) == class) last = next(content, last);

    return .{
        .start = first,
        .end = last,
    };
}

pub fn canUndo(self: *const Editor) bool {
    return self.done > 0;
}

pub fn canRedo(self: *const Editor) bool {
    return self.done < self.step_count;
}

pub fn undo(self: *Editor) void {
    if (!self.canUndo()) return;

    self.done -= 1;
    const step = self.steps[self.done];
    const removed = self.journal[step.from..][0..step.removed];
    self.splice(step.at, step.inserted, removed);
    self.anchor = step.anchor;
    self.caret = step.caret;
    self.joining = false;
    self.version +%= 1;
}

pub fn redo(self: *Editor) void {
    if (!self.canRedo()) return;

    const step = self.steps[self.done];
    self.done += 1;
    const inserted = self.journal[step.from + step.removed ..][0..step.inserted];
    self.splice(step.at, step.removed, inserted);
    self.anchor = step.at + step.inserted;
    self.caret = self.anchor;
    self.joining = false;
    self.version +%= 1;
}

fn replace(self: *Editor, range: Range, value: []const u8, kind: Kind) void {
    self.record(range, value, kind);
    self.splice(range.start, range.end - range.start, value);
    self.anchor = range.start + value.len;
    self.caret = self.anchor;
    self.joining = kind != .other;
    self.version +%= 1;
}

fn splice(self: *Editor, at: usize, removed: usize, value: []const u8) void {
    const tail = self.len - at - removed;
    const from = self.bytes[at + removed ..][0..tail];
    const to = self.bytes[at + value.len ..][0..tail];
    if (value.len < removed) std.mem.copyForwards(u8, to, from) else std.mem.copyBackwards(u8, to, from);
    @memcpy(self.bytes[at..][0..value.len], value);
    self.len = self.len - removed + value.len;
}

fn record(self: *Editor, range: Range, value: []const u8, kind: Kind) void {
    const removed = self.text()[range.start..range.end];
    self.step_count = self.done;
    const top = if (self.done > 0) &self.steps[self.done - 1] else null;

    const size = removed.len + value.len;
    if (top) |last|
        if (self.joins(last.*, range, kind, size)) return self.grow(last, removed, value, kind);

    while (self.step_count > 0 and (self.step_count == max_steps or self.used() + size > journal_capacity))
        self.forgetOldest();
    if (size > journal_capacity) {
        // A step that is not kept would leave the ones before it wrong.
        self.step_count = 0;
        self.done = 0;

        return;
    }

    const from = self.used();
    @memcpy(self.journal[from..][0..removed.len], removed);
    @memcpy(self.journal[from + removed.len ..][0..value.len], value);
    self.steps[self.step_count] = .{
        .at = range.start,
        .removed = removed.len,
        .inserted = value.len,
        .from = from,
        .anchor = self.anchor,
        .caret = self.caret,
        .kind = kind,
    };
    self.step_count += 1;
    self.done = self.step_count;
}

fn joins(self: *const Editor, last: Step, range: Range, kind: Kind, size: usize) bool {
    if (!self.joining or last.kind != kind) return false;
    if (self.used() + size > journal_capacity) return false;

    return switch (kind) {
        .typing => last.at + last.inserted == range.start,
        .erasing => last.at == range.end,
        .deleting => last.at == range.start,
        .other => false,
    };
}

// The last step is the newest one, so its bytes end the journal.
fn grow(self: *Editor, last: *Step, removed: []const u8, value: []const u8, kind: Kind) void {
    switch (kind) {
        .typing => {
            @memcpy(self.journal[last.end()..][0..value.len], value);
            last.inserted += value.len;
        },
        .erasing => {
            const kept = self.journal[last.from..][0..last.removed];
            std.mem.copyBackwards(u8, self.journal[last.from + removed.len ..][0..kept.len], kept);
            @memcpy(self.journal[last.from..][0..removed.len], removed);
            last.removed += removed.len;
            last.at -= removed.len;
        },
        .deleting => {
            @memcpy(self.journal[last.end()..][0..removed.len], removed);
            last.removed += removed.len;
        },
        .other => unreachable,
    }
}

fn used(self: *const Editor) usize {
    return if (self.step_count == 0) 0 else self.steps[self.step_count - 1].end();
}

fn forgetOldest(self: *Editor) void {
    const size = self.steps[0].end();
    const rest = self.used() - size;
    std.mem.copyForwards(u8, self.journal[0..rest], self.journal[size..][0..rest]);
    std.mem.copyForwards(Step, self.steps[0 .. self.step_count - 1], self.steps[1..self.step_count]);
    self.step_count -= 1;
    self.done -|= 1;
    for (self.steps[0..self.step_count]) |*step| step.from -= size;
}

fn reach(self: *const Editor, toward: Direction, unit: Unit) usize {
    const content = self.text();

    return switch (unit) {
        .character => if (toward == .forward) next(content, self.caret) else previous(content, self.caret),
        .whole => if (toward == .forward) content.len else 0,
        .word => if (toward == .forward) wordEnd(content, self.caret) else wordStart(content, self.caret),
    };
}

// The closest place at or before `at` that stands between characters.
fn boundaryAt(self: *const Editor, at: usize) usize {
    const content = self.text();
    if (at >= content.len) return content.len;

    var place_at: usize = 0;
    while (true) {
        const after = next(content, place_at);
        if (after > at) return place_at;
        place_at = after;
    }
}

// Copies what can be typed of `value` into `into`, as much as fits.
fn clean(value: []const u8, into: []u8) usize {
    var count: usize = 0;
    var at: usize = 0;
    while (at < value.len) {
        const size = std.unicode.utf8ByteSequenceLength(value[at]) catch {
            at += 1;
            continue;
        };
        if (at + size > value.len) break;

        const character = value[at..][0..size];
        at += size;
        if (decode(character) == null) continue;

        const byte = character[0];
        if (size == 1 and (byte == '\n' or byte == '\r' or byte == '\t')) {
            if (count == into.len) break;
            into[count] = ' ';
            count += 1;
            continue;
        }
        if (size == 1 and (byte < 0x20 or byte == 0x7f)) continue;
        if (count + size > into.len) break;

        @memcpy(into[count..][0..size], character);
        count += size;
    }

    return count;
}

fn decode(bytes: []const u8) ?u21 {
    return switch (bytes.len) {
        1 => if (bytes[0] < 0x80) bytes[0] else null,
        2 => std.unicode.utf8Decode2(bytes[0..2].*) catch null,
        3 => std.unicode.utf8Decode3(bytes[0..3].*) catch null,
        4 => std.unicode.utf8Decode4(bytes[0..4].*) catch null,
        else => null,
    };
}

fn codepointAt(content: []const u8, at: usize) struct { u21, usize } {
    const size = std.unicode.utf8ByteSequenceLength(content[at]) catch return .{
        0xfffd,
        1,
    };
    if (at + size > content.len) return .{
        0xfffd,
        1,
    };
    const value = decode(content[at..][0..size]) orelse return .{
        0xfffd,
        1,
    };

    return .{
        value,
        size,
    };
}

// What joins the character before it, so the two are one to the eye.
fn joinsBefore(value: u21) bool {
    return switch (value) {
        0x0300...0x036f,
        0x1ab0...0x1aff,
        0x1dc0...0x1dff,
        0x200c...0x200d,
        0x20d0...0x20ff,
        0x3099...0x309a,
        0xfe00...0xfe0f,
        0xfe20...0xfe2f,
        0x1f3fb...0x1f3ff,
        0xe0020...0xe007f,
        0xe0100...0xe01ef,
        => true,
        else => false,
    };
}

fn isRegional(value: u21) bool {
    return value >= 0x1f1e6 and value <= 0x1f1ff;
}

// Where the character that starts at `at` ends.
fn next(content: []const u8, at: usize) usize {
    if (at >= content.len) return content.len;

    const first, const size = codepointAt(content, at);
    var end = at + size;
    var after_joiner = false;
    var regional = isRegional(first);
    while (end < content.len) {
        const value, const length = codepointAt(content, end);
        const pairs = regional and isRegional(value);
        if (!joinsBefore(value) and !after_joiner and !pairs) break;

        after_joiner = value == 0x200d;
        regional = false;
        end += length;
    }

    return end;
}

// Where the character that ends at `at` starts.
fn previous(content: []const u8, at: usize) usize {
    var start: usize = 0;
    while (true) {
        const end = next(content, start);
        if (end >= at) return start;
        start = end;
    }
}

const Class = enum {
    hiragana,
    kanji,
    katakana,
    letter,
    mark,
    space,
};

fn classAt(content: []const u8, at: usize) Class {
    const value, _ = codepointAt(content, at);

    return switch (value) {
        ' ', '\t', 0x3000 => .space,
        '0'...'9', 'A'...'Z', 'a'...'z', '_' => .letter,
        0x21...0x2f, 0x3a...0x40, 0x5b...0x5e, 0x60, 0x7b...0x7e => .mark,
        0x2000...0x206f, 0x3001...0x303f, 0xff01...0xff0f, 0xff1a...0xff20, 0xff3b...0xff40, 0xff5b...0xff65 => .mark,
        0x3040...0x309f => .hiragana,
        0x30a0...0x30ff, 0x31f0...0x31ff, 0xff66...0xff9f => .katakana,
        0x3400...0x4dbf, 0x4e00...0x9fff, 0xf900...0xfaff, 0x20000...0x3ffff => .kanji,
        else => .letter,
    };
}

// The end of the word at or after `at`, past the spaces before it.
fn wordEnd(content: []const u8, at: usize) usize {
    var end = at;
    while (end < content.len and classAt(content, end) == .space) end = next(content, end);
    if (end == content.len) return end;

    const class = classAt(content, end);
    while (end < content.len and classAt(content, end) == class) end = next(content, end);

    return end;
}

// The start of the word before `at`, past the spaces after it.
fn wordStart(content: []const u8, at: usize) usize {
    var start = at;
    while (start > 0 and classAt(content, previous(content, start)) == .space) start = previous(content, start);
    if (start == 0) return 0;

    const class = classAt(content, previous(content, start));
    while (start > 0 and classAt(content, previous(content, start)) == class) start = previous(content, start);

    return start;
}

fn editorOf(value: []const u8) Editor {
    var editor: Editor = .{};
    editor.set(value);

    return editor;
}

test "typing goes in at the caret and replaces the selection" {
    var editor = editorOf("hello");
    editor.move(.backward, .character, false);
    editor.insert("p");
    try std.testing.expectEqualStrings("hellpo", editor.text());

    editor.move(.backward, .whole, true);
    editor.insert("o");
    try std.testing.expectEqualStrings("oo", editor.text());
    try std.testing.expectEqual(1, editor.caret);
}

test "a line break becomes a space and what does not fit stays out" {
    var editor = editorOf("");
    editor.insert("a\nb\r\x01c");
    try std.testing.expectEqualStrings("a b c", editor.text());

    var full = editorOf("");
    full.insert(&(@as([capacity - 1]u8, @splat('x'))));
    full.insert("あい");
    try std.testing.expectEqual(capacity - 1, full.len);
}

test "the caret steps over a character as one sees it" {
    var editor = editorOf("e\u{301}👍🏽日");
    editor.move(.backward, .character, false);
    try std.testing.expectEqualStrings("e\u{301}👍🏽", editor.text()[0..editor.caret]);
    editor.move(.backward, .character, false);
    try std.testing.expectEqualStrings("e\u{301}", editor.text()[0..editor.caret]);

    editor.erase(.backward, .character);
    try std.testing.expectEqualStrings("👍🏽日", editor.text());
}

test "a word ends where the kind of character changes" {
    var editor = editorOf("open the 東京タワー, now");
    editor.select(0, 0);
    editor.move(.forward, .word, false);
    try std.testing.expectEqual(4, editor.caret);
    editor.move(.forward, .word, false);
    try std.testing.expectEqualStrings("open the", editor.text()[0..editor.caret]);
    editor.move(.forward, .word, false);
    try std.testing.expectEqualStrings("open the 東京", editor.text()[0..editor.caret]);

    const word = editor.wordAt(editor.caret);
    try std.testing.expectEqualStrings("タワー", editor.text()[word.start..word.end]);

    editor.move(.forward, .whole, false);
    editor.erase(.backward, .word);
    try std.testing.expectEqualStrings("open the 東京タワー, ", editor.text());
}

test "an arrow ends the selection on its side" {
    var editor = editorOf("abcdef");
    editor.select(1, 4);
    editor.move(.backward, .character, false);
    try std.testing.expectEqual(Range{
        .start = 1,
        .end = 1,
    }, editor.selection());

    editor.select(1, 4);
    editor.move(.forward, .character, true);
    try std.testing.expectEqualStrings("bcde", editor.selected());
}

test "typing and erasing are undone a run at a time" {
    var editor = editorOf("");
    editor.insert("a");
    editor.insert("b");
    editor.insert("c");
    editor.move(.backward, .character, false);
    editor.insert("X");
    editor.erase(.backward, .character);
    editor.erase(.backward, .character);
    try std.testing.expectEqualStrings("ac", editor.text());

    editor.undo();
    try std.testing.expectEqualStrings("abXc", editor.text());
    editor.undo();
    try std.testing.expectEqualStrings("abc", editor.text());
    try std.testing.expectEqual(2, editor.caret);
    editor.undo();
    try std.testing.expectEqualStrings("", editor.text());
    try std.testing.expect(!editor.canUndo());

    editor.redo();
    editor.redo();
    try std.testing.expectEqualStrings("abXc", editor.text());
    try std.testing.expectEqual(3, editor.caret);

    editor.insert("Y");
    try std.testing.expect(!editor.canRedo());
}

test "the oldest steps go when there are too many" {
    var editor = editorOf("");
    for (0..max_steps + 10) |_| {
        editor.insert("a");
        editor.select(0, 0);
    }
    try std.testing.expectEqual(max_steps, editor.step_count);

    for (0..max_steps) |_| editor.undo();
    try std.testing.expectEqual(10, editor.len);
    try std.testing.expect(!editor.canUndo());
}
