/*
 * Sets the X11 primary output by connector name and nothing else.
 *
 * `xrandr --output NAME --primary` also re-applies the whole CRTC layout,
 * moving it to the origin when an output sits at a negative position.
 * XWayland refuses that with BadValue and the primary is never set.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <xcb/randr.h>
#include <xcb/xcb.h>

int
main(int argc, char **argv)
{
	if (argc != 2 || !argv[1][0]) {
		fprintf(stderr, "usage: %s OUTPUT\n", argv[0]);
		return 2;
	}
	const char *wanted = argv[1];
	size_t wanted_len = strlen(wanted);

	int screen_nbr = 0;
	xcb_connection_t *conn = xcb_connect(NULL, &screen_nbr);
	if (xcb_connection_has_error(conn)) {
		fprintf(stderr, "x11-primary: cannot connect to the X server\n");
		xcb_disconnect(conn);
		return 1;
	}

	xcb_screen_iterator_t it = xcb_setup_roots_iterator(xcb_get_setup(conn));
	for (int i = 0; i < screen_nbr && it.rem; i++) {
		xcb_screen_next(&it);
	}
	if (!it.rem) {
		fprintf(stderr, "x11-primary: no X screen\n");
		xcb_disconnect(conn);
		return 1;
	}
	xcb_window_t root = it.data->root;

	xcb_randr_get_screen_resources_current_reply_t *res =
		xcb_randr_get_screen_resources_current_reply(conn,
			xcb_randr_get_screen_resources_current(conn, root), NULL);
	if (!res) {
		fprintf(stderr, "x11-primary: RandR is not available\n");
		xcb_disconnect(conn);
		return 1;
	}

	xcb_randr_output_t found = XCB_NONE;
	xcb_randr_output_t *outputs = xcb_randr_get_screen_resources_current_outputs(res);
	int n_outputs = xcb_randr_get_screen_resources_current_outputs_length(res);
	for (int i = 0; i < n_outputs && found == XCB_NONE; i++) {
		xcb_randr_get_output_info_reply_t *info =
			xcb_randr_get_output_info_reply(conn,
				xcb_randr_get_output_info(conn, outputs[i], res->config_timestamp), NULL);
		if (!info) {
			continue;
		}
		size_t len = (size_t)xcb_randr_get_output_info_name_length(info);
		if (info->connection == XCB_RANDR_CONNECTION_CONNECTED && len == wanted_len
				&& memcmp(xcb_randr_get_output_info_name(info), wanted, len) == 0) {
			found = outputs[i];
		}
		free(info);
	}
	free(res);

	if (found == XCB_NONE) {
		fprintf(stderr, "x11-primary: no connected output named %s\n", wanted);
		xcb_disconnect(conn);
		return 1;
	}

	xcb_generic_error_t *err = xcb_request_check(conn,
		xcb_randr_set_output_primary_checked(conn, root, found));
	if (err) {
		fprintf(stderr, "x11-primary: the X server refused (error %d)\n", err->error_code);
		free(err);
		xcb_disconnect(conn);
		return 1;
	}

	xcb_disconnect(conn);
	return 0;
}
