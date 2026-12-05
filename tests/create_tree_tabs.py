#!/usr/bin/env python3
# Opens a window whose tabs form this tree, for checking the tree-style left
# tab bar (Settings > Advanced > “Show tabs on the left or right as a tree?”,
# with the tab bar on the left):
#
#   ST
#     QA:  terminal1, terminal2
#     STE: terminal1, terminal2
#
# Run it from the app's own Scripts menu (copy it into the app's Scripts
# folder: Scripts > Manage > Reveal Scripts in Finder), so it talks to that
# app even when it uses its own settings suite. The Python API must be on
# (Settings > General > Magic > Enable Python API).

import iterm2


async def main(connection):
    app = await iterm2.async_get_app(connection)
    window = await iterm2.Window.async_create(connection)
    tabs = [window.current_tab]
    for _ in range(3):
        tabs.append(await window.async_create_tab())
    for tab, title in zip(tabs, ["terminal1", "terminal2", "terminal1", "terminal2"]):
        await tab.async_set_title(title)

    st = await window.async_create_tab_group("ST", tabs, iterm2.Color(47, 111, 235))
    await window.async_create_tab_group("QA", tabs[0:2], iterm2.Color(142, 68, 217), parent=st)
    await window.async_create_tab_group("STE", tabs[2:4], iterm2.Color(31, 157, 85), parent=st)
    await app.async_refresh()


iterm2.run_until_complete(main)
