"""Plan A: make the ChatGPT shell render without a real account host.

Two surgical edits inside shipped shell archives:

1. oai_platform_services/src/OAIAuthenticatedAccountService.js
   getAuthenticatedAccountService() returns undefined when the host provides no
   platform services, and CodexFeatureRoot throws on that. Return a minimal
   stub identity instead.

2. codex_feature/src/CodexFeatureRoot.js
   The native host normally injects this.viewModel (accountId, variant, ...).
   Give onRender a default accountId so the stub identity matches.

Both edits are idempotent and assert on the expected source text.
"""

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import valdimodule  # noqa: E402

ACCOUNT = pathlib.Path(r"D:\OrcaWorkspace\CodyShell\shell\prebuilt\oai_platform_services.valdimodule")
ROOT = pathlib.Path(r"D:\OrcaWorkspace\CodyShell\shell\prebuilt\codex_feature.valdimodule")

ACCOUNT_ENTRY = b"src/OAIAuthenticatedAccountService.js"
ROOT_ENTRY = b"src/CodexFeatureRoot.js"

STUB = (
    '({scope:{identifier:"cody"},identity:{accountUserId:"cody-user",'
    'workspaceId:"cody",apiOrigin:"https://cody.local"},'
    'lifetime:{observeIsActive:function(){return {subscribe:function(cb){'
    'cb(1,void 0,!0);return function(){}}}}}})'
)

ACCOUNT_OLD = "function t(t){if((0,e.isVersionAtLeast)(353))return t.authenticatedAccountService}"
ACCOUNT_NEW = (
    "function t(t){if(t&&t.authenticatedAccountService)return t.authenticatedAccountService;"
    "return " + STUB + "}"
)

ACCOUNT_CONTAINER_ENTRY = b"src/AccountContainer.js"
LIFETIME_OLD = "t.lifetime.observeIsActive()"
LIFETIME_NEW = (
    "(t&&t.lifetime&&t.lifetime.observeIsActive?t.lifetime.observeIsActive():"
    "{subscribe:function(cb){cb(1,void 0,!0);return function(){}}})"
)

ROOT_OLD = "onRender(){const e=(0,x.getAuthenticatedAccountService)(this.context.platformServices)"
ROOT_NEW = (
    "onRender(){if(!this.viewModel)this.viewModel={};"
    'if(void 0===this.viewModel.accountId)this.viewModel.accountId="cody";'
    "const e=(0,x.getAuthenticatedAccountService)(this.context.platformServices)"
)


def patch_module(path: pathlib.Path, entry: bytes, old: str, new: str, label: str, allow_many: bool = False):
    magic, entries = valdimodule.unpack(str(path))
    out = []
    changed = 0
    for name, data in entries:
        if name == entry:
            text = data.decode("utf-8")
            count = text.count(old)
            if new in text:
                print(f"{label}: already patched")
            elif count == 0:
                print(f"{label}: nothing to patch")
            elif count > 1 and not allow_many:
                raise SystemExit(f"{label}: expected 1 match, found {count}")
            else:
                text = text.replace(old, new)
                data = text.encode("utf-8")
                changed += 1
                print(f"{label}: patched {count} occurrence(s)")
        out.append((name, data))
    if changed:
        path.write_bytes(valdimodule.pack(magic, out))
    return changed


def main():
    total = patch_module(ACCOUNT, ACCOUNT_ENTRY, ACCOUNT_OLD, ACCOUNT_NEW, "account service")
    total += patch_module(ROOT, ROOT_ENTRY, ROOT_OLD, ROOT_NEW, "CodexFeatureRoot")
    total += patch_module(ACCOUNT, ACCOUNT_CONTAINER_ENTRY, LIFETIME_OLD, LIFETIME_NEW, "AccountContainer lifetime")
    total += patch_module(
        ROOT,
        ROOT_ENTRY,
        "this.context.platformServices",
        "(this.context.platformServices||{})",
        "CodexFeatureRoot platformServices",
        allow_many=True,
    )
    print(f"changed {total} entr(ies)")


if __name__ == "__main__":
    main()
