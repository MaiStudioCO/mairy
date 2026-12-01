# Shared settings for the build and release scripts.
# The GitHub repo the app checks for updates (owner/name).
MAIRY_REPO="${MAIRY_REPO:-MaiStudioCO/mairy}"
MAIRY_BUNDLE_ID="co.maistudio.mairy"
# The Apple team that signs Mairy. Updates must be signed by this team.
MAIRY_TEAM_ID="7XWWL64VJP"
# Keychain profile saved with: xcrun notarytool store-credentials hibi-notary --team-id 7XWWL64VJP
# (any app on the team can use it).
MAIRY_NOTARY_PROFILE="${MAIRY_NOTARY_PROFILE:-hibi-notary}"
