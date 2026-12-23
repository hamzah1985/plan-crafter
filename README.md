# Plan Crafter

Place 2D architectural symbols directly in SketchUp floor plans. Plan Crafter (CAD Drawer) includes furniture, kitchens, bathroom fixtures, openings, stairs and site elements.

![Dining layouts in the plan symbol catalog](docs/drafting-dining.png)

**Try it** — Open **Extensions → Plan Crafter**. Choose **All** to place an individual object or **Arrangements** for a complete layout. To reuse geometry from your own drawing, right-click the selection and choose **Add Selection to Plan Crafter**.

<details>
<summary>More catalog examples</summary>

![Kitchen layouts](docs/drafting-kitchen.png)
![Living room furniture](docs/drafting-living.png)
![Office symbols](docs/drafting-office.png)

</details>

Source version **1.10.0**, build **34**. The loader and support folder retain the original CAD Drawer names.

## Installation

For an RBZ release, use SketchUp’s **Extension Manager → Install Extension**. The GitHub source ZIP contains development files. To test from source, copy both `cad_drawer.rb` and the `cad_drawer/` folder into the Plugins directory of a SketchUp test profile and restart SketchUp. Load only one copy.

## Contributing

**Pull requests are welcome.** Include the steps to reproduce a bug, your SketchUp version and operating system, and a screenshot for visual changes. Keep production Ruby compatible with SketchUp 2017 and add a regression test when possible.

Run the Ruby suite and the Node.js dialog smoke test from the repository root.

~~~sh
ruby Rakefile test
node test/dialog_smoke.js
~~~

## License

Copyright © 2026 Bogdan Demchenko. Original project code is released under the [GNU General Public License version 3 only](LICENSE). Contributions are welcome under the same license.
