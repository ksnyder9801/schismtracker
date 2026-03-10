/*
 * Schism Tracker - a cross-platform Impulse Tracker clone
 * copyright (c) 2003-2005 Storlek <storlek@rigelseven.com>
 * copyright (c) 2005-2008 Mrs. Brisby <mrs.brisby@nimh.org>
 * copyright (c) 2009 Storlek & Mrs. Brisby
 * copyright (c) 2010-2012 Storlek
 * URL: http://schismtracker.org/
 *
 * This program is free software; you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation; either version 2 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program; if not, write to the Free Software
 * Foundation, Inc., 59 Temple Place, Suite 330, Boston, MA  02111-1307  USA
 */

#include "headers.h"

#include "emscripten-io-hooks.h"

#include <errno.h>

#if defined(__EMSCRIPTEN__)
# include <emscripten.h>

EM_ASYNC_JS(int, schism_emscripten_ensure_dir_loaded_async, (const char *path), {
	const pathString = UTF8ToString(path);

	if (typeof Module === "undefined" || typeof Module.ensureDirLoaded !== "function")
		return 1;

	try {
		await Module.ensureDirLoaded(pathString);
		return 1;
	} catch (e) {
		console.error("ensureDirLoaded failed for", pathString, e);
		return 0;
	}
});

EM_ASYNC_JS(int, schism_emscripten_ensure_file_loaded_async, (const char *path), {
	const pathString = UTF8ToString(path);

	if (typeof Module === "undefined" || typeof Module.ensureFileLoaded !== "function")
		return 1;

	try {
		await Module.ensureFileLoaded(pathString);
		return 1;
	} catch (e) {
		console.error("ensureFileLoaded failed for", pathString, e);
		return 0;
	}
});
#endif

int emscripten_ensure_dir_loaded(const char *path)
{
#if defined(__EMSCRIPTEN__)
	if (!path || !*path) {
		errno = EINVAL;
		return 0;
	}

	if (schism_emscripten_ensure_dir_loaded_async(path))
		return 1;

	errno = EIO;
	return 0;
#else
	(void)path;
	return 1;
#endif
}

int emscripten_ensure_file_loaded(const char *path)
{
#if defined(__EMSCRIPTEN__)
	if (!path || !*path) {
		errno = EINVAL;
		return 0;
	}

	if (schism_emscripten_ensure_file_loaded_async(path))
		return 1;

	errno = EIO;
	return 0;
#else
	(void)path;
	return 1;
#endif
}
