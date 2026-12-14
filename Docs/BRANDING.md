# Calc84 identity and compatibility

The candidate uses **Calc84** for the product, display name, app, modules, tests and support links. The original two-tone 84 mark uses rounded counters and a hand-built four on ink. Run `python3 Scripts/create_icon.py --check` to verify both sizes. The artwork and website are pending owner review.

The visible product is independent of its stored identity. Keep `studio.n3mo.calc84`, entitlements, existing Keychain names, app data container, original preference keys, backup inbox paths, recovery contexts and the cloud prefix `c84/v1/` unchanged. Existing backups still require their original keys. Select an older file in Files or use the independent recovery utility. The file probe relies on actual archive contents. A changed suffix alone neither upgrades nor authenticates an archive.

See [the compatibility allowlist](Brand/compatibility.json) for exact old labels and their reasons. The source and IPA gate is `python3 Scripts/check_brand.py`. Marketing assets cannot include identification codes, keys, unlock steps or real libraries. The public client identifier sent with the provider SDK is distinct from the developer app key supplied by the user. A live account test is required before claiming a provider accepts a new client identity.
