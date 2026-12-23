package flock

import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:slice"
import "core:strings"
import rl "vendor:raylib"

// #region Colors
BACKGROUND_MAIN: rl.Color : {0xDD, 0xDD, 0xDD, 0xFF}
BACKGROUND_MENU_ITEM_INACTIVE: rl.Color : {0xBB, 0xBB, 0xBB, 0xFF}
BACKGROUND_MENU_ITEM_ACTIVE: rl.Color : {0xAA, 0xAA, 0xAA, 0xFF}
// #endregion

input: [dynamic]u8
input_cursor: int

font_size: f32 = 37.0

font_data := #load("assets/font.ttf")

IsKeyPressedRepeat :: proc(key: rl.KeyboardKey) -> bool {
	return rl.IsKeyPressed(key) || rl.IsKeyPressedRepeat(key)
}

close_divisible_int :: proc(origin: $T, divisor: T) -> T {
	INT_TYPE :: i64

	bot := INT_TYPE(origin) / INT_TYPE(divisor)
	bot *= INT_TYPE(divisor)

	if bot < INT_TYPE(origin) do bot += INT_TYPE(divisor)

	return T(bot)
}

// #region Commands
command_help :: proc() {
	fmt.println("help command")
}
// #endregion

// #region Menu item
Command :: struct {
	fn: proc(),
}

Application :: struct {}

MenuItemKind :: union {
	Command,
	Application,
}

MenuItem :: struct {
	name: string,
	as:   MenuItemKind,
}

menu_items: [dynamic]MenuItem
menu_item_cursor: int
// #endregion

// #region XDG desktop entries
Desktop_Entry_State :: enum {
	Unusable,
	Hidden,
	Shown,
}

desktop_entry_name :: proc(path: string) -> (name: string, state: Desktop_Entry_State) {
	data, err := os.read_entire_file(path, context.temp_allocator)
	if err != nil do return
	defer delete(data, context.temp_allocator)

	content := string(data)
	in_desktop_entry := false
	hidden := false
	no_display := false
	raw_name := ""

	for line in strings.split_lines_iterator(&content) {
		trimmed := strings.trim_space(line)
		if len(trimmed) == 0 || trimmed[0] == '#' do continue

		// Don't pick up keys from [Desktop Action ...] or other groups.
		if trimmed[0] == '[' {
			in_desktop_entry = trimmed == "[Desktop Entry]"
			continue
		}
		if !in_desktop_entry do continue

		eq := strings.index_byte(trimmed, '=')
		if eq < 0 do continue

		key := strings.trim_space(trimmed[:eq])
		value := strings.trim_space(trimmed[eq + 1:])

		switch key {
		case "Name":
			raw_name = value
		case "Hidden":
			hidden = value == "true"
		case "NoDisplay":
			no_display = value == "true"
		}
	}

	if hidden || no_display do return "", .Hidden
	if len(raw_name) == 0 do return "", .Unusable

	return strings.clone(raw_name), .Shown
}

// Desktop IDs use the path relative to the applications directory with the
// directory separator replaced by a dash.
desktop_id :: proc(apps_dir, path: string) -> string {
	rel, rel_err := filepath.rel(apps_dir, path, context.temp_allocator)
	if rel_err != .None do return ""

	id, _ := strings.replace_all(rel, "/", "-", context.temp_allocator)
	id, _ = strings.replace_all(id, "\\", "-", context.temp_allocator)
	return id
}

load_desktop_entries_from_dir :: proc(apps_dir: string, seen: ^map[string]struct{}) {
	if !os.is_directory(apps_dir) do return

	w := os.walker_create(apps_dir)
	defer os.walker_destroy(&w)

	for info in os.walker_walk(&w) {
		if info.type != .Regular do continue
		if !strings.has_suffix(info.name, ".desktop") do continue

		id := desktop_id(apps_dir, info.fullpath)
		if _, exists := seen^[id]; exists do continue

		name, state := desktop_entry_name(info.fullpath)
		if state == .Unusable do continue

		// A hidden/no-display entry in a higher-priority directory suppresses
		// entries with the same desktop ID in lower-priority directories.
		seen^[id] = {}
		if state == .Hidden do continue

		append(&menu_items, MenuItem{name = name, as = Application{}})
	}
	if path, walk_err := os.walker_error(&w); walk_err != nil {
		fmt.eprintfln("flock: failed to walk %s: %s", path, walk_err)
	}
}

load_xdg_desktop_entries :: proc() {
	seen := make(map[string]struct{})
	defer delete(seen)

	// XDG_DATA_HOME defaults to ~/.local/share when it is unset or empty.
	data_home := os.get_env("XDG_DATA_HOME", context.temp_allocator)
	if len(data_home) == 0 {
		home := os.get_env("HOME", context.temp_allocator)
		if len(home) > 0 {
			joined, err := filepath.join({home, ".local", "share"}, context.temp_allocator)
			if err == nil do data_home = joined
		}
	}
	if len(data_home) > 0 {
		apps_dir, err := filepath.join({data_home, "applications"}, context.temp_allocator)
		if err == nil do load_desktop_entries_from_dir(apps_dir, &seen)
	}

	// XDG_DATA_DIRS includes /usr/share by default. Entries in data_home take
	// precedence over entries with the same desktop ID found here.
	data_dirs := os.get_env("XDG_DATA_DIRS", context.temp_allocator)
	if len(data_dirs) == 0 do data_dirs = "/usr/local/share:/usr/share"

	for data_dir in strings.split_iterator(&data_dirs, ":") {
		if len(data_dir) == 0 do continue

		apps_dir, err := filepath.join({data_dir, "applications"}, context.temp_allocator)
		if err == nil do load_desktop_entries_from_dir(apps_dir, &seen)
	}

	slice.sort_by(menu_items[:], proc(a, b: MenuItem) -> bool {
		return strings.compare(a.name, b.name) < 0
	})
}
// #endregion

main :: proc() {
	load_xdg_desktop_entries()

	//rl.InitWindow(512, 629, "flock")
	rl.InitWindow(
		auto_cast (close_divisible_int(500, int(font_size))),
		auto_cast (close_divisible_int(600, int(font_size))),
		"flock",
	)
	defer rl.CloseWindow()

	font := rl.LoadFontFromMemory(
		".ttf",
		raw_data(font_data),
		auto_cast (len(font_data)),
		auto_cast (font_size),
		{},
		0,
	)
	defer rl.UnloadFont(font)

	width_of_one_character := rl.MeasureTextEx(font, " ", font_size, 0).x

	characters_in_one_line: int = int(f32(rl.GetScreenWidth()) / width_of_one_character)
	lines_in_a_window: int = int(f32(rl.GetScreenHeight()) / font_size)

	for !rl.WindowShouldClose() {
		free_all(context.temp_allocator)

		if input_cursor >= len(input) do input_cursor = len(input)
		if input_cursor < 0 do input_cursor = 0

		if menu_item_cursor >= len(menu_items) do menu_item_cursor = len(menu_items) - 1
		if menu_item_cursor < 0 do menu_item_cursor = 0

		rl.BeginDrawing()
		defer rl.EndDrawing()

		rl.ClearBackground(BACKGROUND_MAIN)

		// Draw text input
		{
			top_left := rl.Vector2{0, 0}

			chunk := (input_cursor - 1) / characters_in_one_line
			start_at := chunk * characters_in_one_line

			s := strings.clone_to_cstring(string(input[start_at:]), context.temp_allocator)
			rl.DrawTextEx(font, s, top_left, font_size, 0, rl.BLACK)

			cursor_from_start := input_cursor - start_at
			cursor_pos :=
				top_left + rl.Vector2{f32(cursor_from_start) * width_of_one_character - 1, 0}

			rl.DrawRectangleV(cursor_pos, {2, font_size}, rl.BLACK)

			rl.DrawRectangleV(
				top_left + rl.Vector2{0, font_size},
				rl.Vector2{auto_cast (rl.GetScreenWidth()), 1},
				rl.BLACK,
			)
		}

		// Draw menu items
		{
			chunk := menu_item_cursor / (lines_in_a_window - 1)
			start_at := chunk * (lines_in_a_window - 1)

			i := start_at
			for it in menu_items[start_at:] {
				y := rl.Vector2{0, font_size * f32(i - start_at + 1)}

				name := strings.clone_to_cstring(it.name, context.temp_allocator)

				is_active := i == menu_item_cursor
				background_color :=
					is_active ? BACKGROUND_MENU_ITEM_ACTIVE : BACKGROUND_MENU_ITEM_INACTIVE

				rl.DrawRectangleV(
					y,
					{auto_cast (rl.GetScreenWidth()), font_size},
					background_color,
				)
				rl.DrawTextEx(font, name, y, font_size, 0, rl.BLACK)

				i += 1
			}
		}

		// INput handling
		if IsKeyPressedRepeat(rl.KeyboardKey.BACKSPACE) {
			if len(input) > 0 {
				ordered_remove(&input, input_cursor - 1)
				input_cursor -= 1
			}
		} else if IsKeyPressedRepeat(rl.KeyboardKey.LEFT) {
			input_cursor -= 1
		} else if IsKeyPressedRepeat(rl.KeyboardKey.RIGHT) {
			input_cursor += 1
		} else if IsKeyPressedRepeat(rl.KeyboardKey.UP) {
			menu_item_cursor -= 1
		} else if IsKeyPressedRepeat(rl.KeyboardKey.DOWN) {
			menu_item_cursor += 1
		} else if IsKeyPressedRepeat(rl.KeyboardKey.ENTER) {
			menu_item := menu_items[menu_item_cursor]

			fmt.println(menu_item)
			switch v in menu_item.as {
			case Command:
				v.fn()
			case Application:
			}
		} else {
			char := rl.GetCharPressed()
			if char != 0 && char < 255 {
				inject_at(&input, input_cursor, cast(u8)char)
				input_cursor += 1
			}
		}
	}
}
