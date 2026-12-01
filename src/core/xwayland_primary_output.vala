namespace Singularity {

    /**
     * Keeps the X11 primary output in step with the shell monitor.
     *
     * X11 apps under XWayland (Steam and Proton games, Wine, older toolkits)
     * ask the X server which output is primary and place themselves there.
     * With no primary set they fall back to the first output, whichever
     * display the user picked as shell monitor.
     *
     * The primary is set by the singularity-x11-primary helper, not xrandr:
     * xrandr re-applies the whole layout along with it, which XWayland
     * refuses whenever an output sits at a negative position.
     */
    public class XwaylandPrimaryOutput : Object {
        public const string MARKER_START = "# BEGIN SINGULARITY PRIMARY OUTPUT";
        public const string MARKER_END = "# END SINGULARITY PRIMARY OUTPUT";
        public const string HELPER_NAME = "singularity-x11-primary";

        /** Connector names are written into a shell script, so keep them plain. */
        public static bool is_valid_connector(string? connector) {
            if (connector == null || connector == "") return false;
            if (connector.has_prefix("-")) return false;
            for (int i = 0; i < connector.length; i++) {
                char c = connector[i];
                if (!c.isalnum() && c != '-' && c != '_' && c != '.' && c != ':') return false;
            }
            return true;
        }

        /**
         * Returns the xinitrc contents with the managed block set to the given
         * connector, or removed when the connector is not usable. Everything
         * outside the block is kept as it is.
         */
        public static string rewrite_xinitrc(string existing, string? connector, string helper) {
            string body = "";
            bool skip = false;
            if (existing != "") {
                string[] lines = existing.split("\n");
                for (int i = 0; i < lines.length; i++) {
                    string line = lines[i];
                    if (line == MARKER_START) {
                        skip = true;
                        continue;
                    }
                    if (skip) {
                        if (line == MARKER_END) skip = false;
                        continue;
                    }
                    if (i + 1 < lines.length || line != "") body += line + "\n";
                }
            }
            if (!is_valid_connector(connector)) return body;
            if (body.strip() == "") body = "#!/bin/sh\n";
            body += MARKER_START + "\n";
            string quoted = GLib.Shell.quote(helper);
            body += "[ -x %s ] && %s %s >/dev/null 2>&1\n".printf(quoted, quoted, connector);
            body += MARKER_END + "\n";
            return body;
        }

        /**
         * Writes the block into labwc's xinitrc, which runs on every XWayland
         * start, and sets the primary on the running X server if there is one.
         * The helper is looked up in libexec_dir.
         */
        public static void apply(string? connector, string libexec_dir) {
            string helper = GLib.Path.build_filename(libexec_dir, HELPER_NAME);
            write_xinitrc(connector, helper);
            if (!is_valid_connector(connector)) return;
            if (GLib.Environment.get_variable("DISPLAY") == null) return;
            try {
                new GLib.Subprocess(GLib.SubprocessFlags.STDOUT_SILENCE
                    | GLib.SubprocessFlags.STDERR_SILENCE, helper, connector);
            } catch (GLib.Error e) {
                debug("x11 primary output: %s failed: %s", HELPER_NAME, e.message);
            }
        }

        private static void write_xinitrc(string? connector, string helper) {
            try {
                string dir = GLib.Path.build_filename(GLib.Environment.get_user_config_dir(), "labwc");
                string path = GLib.Path.build_filename(dir, "xinitrc");
                string existing = "";
                if (GLib.FileUtils.test(path, FileTest.EXISTS))
                    GLib.FileUtils.get_contents(path, out existing);
                string updated = rewrite_xinitrc(existing, connector, helper);
                if (updated == existing) return;
                GLib.DirUtils.create_with_parents(dir, 0700);
                GLib.FileUtils.set_contents(path, updated);
                Posix.chmod(path, 0700);
            } catch (GLib.Error e) {
                warning("x11 primary output: failed to update labwc xinitrc: %s", e.message);
            }
        }
    }
}
