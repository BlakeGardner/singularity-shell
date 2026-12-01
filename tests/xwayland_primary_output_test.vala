using Singularity;

private const string XRESOURCES_BLOCK =
    "# BEGIN SINGULARITY XRESOURCES\n"
    + "xrdb -merge <<'SINGULARITY_XRESOURCES'\n"
    + "Xft.dpi:\t96\n"
    + "SINGULARITY_XRESOURCES\n"
    + "# END SINGULARITY XRESOURCES\n";

private const string HELPER = "/opt/local/libexec/singularity-x11-primary";

private string block_for(string connector) {
    return XwaylandPrimaryOutput.MARKER_START + "\n"
        + "[ -x '" + HELPER + "' ] && '" + HELPER + "' " + connector + " >/dev/null 2>&1\n"
        + XwaylandPrimaryOutput.MARKER_END + "\n";
}

private void test_valid_connector() {
    assert(XwaylandPrimaryOutput.is_valid_connector("DP-2"));
    assert(XwaylandPrimaryOutput.is_valid_connector("HDMI-A-1"));
    assert(XwaylandPrimaryOutput.is_valid_connector("eDP-1"));
    assert(!XwaylandPrimaryOutput.is_valid_connector(null));
    assert(!XwaylandPrimaryOutput.is_valid_connector(""));
    assert(!XwaylandPrimaryOutput.is_valid_connector("--off"));
    assert(!XwaylandPrimaryOutput.is_valid_connector("DP-2; rm -rf ~"));
    assert(!XwaylandPrimaryOutput.is_valid_connector("DP 2"));
    assert(!XwaylandPrimaryOutput.is_valid_connector("$(reboot)"));
    assert(!XwaylandPrimaryOutput.is_valid_connector("DP-2\nreboot"));
}

private void test_empty_file() {
    assert(XwaylandPrimaryOutput.rewrite_xinitrc("", "DP-2", HELPER)
        == "#!/bin/sh\n" + block_for("DP-2"));
    assert(XwaylandPrimaryOutput.rewrite_xinitrc("", "", HELPER) == "");
}

private void test_keeps_other_content() {
    string existing = "#!/bin/sh\n" + XRESOURCES_BLOCK + "xsetroot -solid black\n";
    string updated = XwaylandPrimaryOutput.rewrite_xinitrc(existing, "DP-2", HELPER);
    assert(updated == existing + block_for("DP-2"));
}

private void test_replaces_block() {
    string existing = "#!/bin/sh\n" + block_for("DP-1") + XRESOURCES_BLOCK;
    string updated = XwaylandPrimaryOutput.rewrite_xinitrc(existing, "DP-2", HELPER);
    assert(updated == "#!/bin/sh\n" + XRESOURCES_BLOCK + block_for("DP-2"));
    assert(!updated.contains("DP-1"));
}

private void test_stable_when_unchanged() {
    string once = XwaylandPrimaryOutput.rewrite_xinitrc("#!/bin/sh\n" + XRESOURCES_BLOCK, "DP-2", HELPER);
    assert(XwaylandPrimaryOutput.rewrite_xinitrc(once, "DP-2", HELPER) == once);
}

private void test_quotes_helper_path() {
    string updated = XwaylandPrimaryOutput.rewrite_xinitrc("", "DP-2", "/opt/my apps/it's/helper");
    assert(updated.contains("[ -x '/opt/my apps/it'\\''s/helper' ] && '/opt/my apps/it'\\''s/helper' DP-2 "));
}

private void test_removes_block() {
    string existing = "#!/bin/sh\n" + XRESOURCES_BLOCK + block_for("DP-2");
    assert(XwaylandPrimaryOutput.rewrite_xinitrc(existing, "", HELPER)
        == "#!/bin/sh\n" + XRESOURCES_BLOCK);
    assert(XwaylandPrimaryOutput.rewrite_xinitrc(existing, "DP-2; reboot", HELPER)
        == "#!/bin/sh\n" + XRESOURCES_BLOCK);
}

public int main(string[] args) {
    Test.init(ref args);
    Test.add_func("/xwayland-primary-output/valid-connector", test_valid_connector);
    Test.add_func("/xwayland-primary-output/empty-file", test_empty_file);
    Test.add_func("/xwayland-primary-output/keeps-other-content", test_keeps_other_content);
    Test.add_func("/xwayland-primary-output/replaces-block", test_replaces_block);
    Test.add_func("/xwayland-primary-output/stable-when-unchanged", test_stable_when_unchanged);
    Test.add_func("/xwayland-primary-output/removes-block", test_removes_block);
    Test.add_func("/xwayland-primary-output/quotes-helper-path", test_quotes_helper_path);
    return Test.run();
}
