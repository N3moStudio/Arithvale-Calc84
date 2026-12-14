# Rights review for Calc84 0.16.0 (32)

## Repository evidence

The source baseline is `5774c88f0d419d297ff7fed1351ef5e71911f598`. The license in [ad8af8d](https://github.com/N3moStudio/Calc84/commit/ad8af8d149ba3273df4f7d80a576cfab31df036f) and [the preserved MIT grant](LEGACY-MIT-LICENSE.txt) share Git blob `403c8b977dbf899aff6804b4086364597434022e`. The first reserved-rights notice at `b05154f` directly follows that revision. It expressly preserved MIT material, including inherited portions of later files.

The 95 commits after the MIT cutoff through the baseline record 20 commits from HonorableLordFishy and 75 from Naithik Gajula. These are Git author labels. The checked tree and commit messages contained no contributor agreement or explicit chain of assignments for that entire range. They do not establish whether those contributors are the same legal person or have separately authorized the studio.

## Review before redistribution

1. Confirm that N3mo Studio owns or has authority to license each post-cutoff contribution offered under [the source license](../LICENSE). Identify portions that remain under other terms. Retain authors’ original credits. Obtain the appropriate permission or omit any portion without adequate rights.
2. [Native Settings Kit provenance](../UI/NativeSettingsKit/PROVENANCE.md) records reuse authorization and two notices. Its [restricted additions](../UI/NativeSettingsKit/LICENSES/Elsepin-New-Additions.txt) need separate permission for any use outside that authorization. The kit is retained as a reference. Adapted settings code and redistributed source bundles require their own scope check.
3. Keep both [original notices](../UI/NativeSettingsKit/LICENSES) and the complete [bundled component notices](../Sources/Calc84/Resources/ThirdParty). Compare the actual SDK and binary dependency versions against their supplied licenses before distribution. A resource match alone cannot establish ownership of proprietary code.
4. Confirm artwork, website content and font provenance separately. The app source license permits accurate credit and leaves brand and website rights outside its grant. Check every exported website file before publishing.
5. Check packaged notices on the exact device archive and the source distribution. The app should open the relevant notices offline from **Settings → About → Third-party notices**. Preserve the original MediaInfo HTML as well as its readable in-app copy.

The [MIT terms](https://opensource.org/license/mit) allow sales of covered MIT material with the required notices. The new no-sale rule applies only to work licensed under the Calc84 Source License. See [copyright ownership and transfer](https://www.copyright.gov/title17/92chap2.html) for background on why a commit log alone cannot settle ownership.

## Reproduce the history check

```sh
git merge-base --is-ancestor ad8af8d 5774c88
git rev-parse ad8af8d:LICENSE 5774c88:Docs/LEGACY-MIT-LICENSE.txt
git show -s --format='%h %p %an %s' b05154f
git shortlog -sn ad8af8d..5774c88
git log --format='%h %an %s' 5774c88 -- LICENSE Docs/LEGACY-MIT-LICENSE.txt
git diff --exit-code 5774c88 -- Docs/LEGACY-MIT-LICENSE.txt UI/NativeSettingsKit/LICENSES
```

Public simulator testing and sanitized captures are approved. The website and installable app remain subject to separate approval.
