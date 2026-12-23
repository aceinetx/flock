package flock

import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:slice"
import "core:strings"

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
