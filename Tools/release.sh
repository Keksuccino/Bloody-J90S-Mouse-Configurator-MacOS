#!/bin/zsh
# Builds the download for a GitHub release: signed with Developer ID, notarized by Apple and stapled.
# Needs the team's Apple Developer account signed in to Xcode; Xcode creates the Developer ID certificate if needed.
# Output: build/dist/Mouse-Configurator-<version>.zip
set -euo pipefail
root=${0:A:h:h}
cd $root
version=$(sed -nE 's/^ *MARKETING_VERSION: *"?([^"]*)"?$/\1/p' project.yml)
archive=build/Archive/MouseConfigurator.xcarchive
notarized=build/Archive/Notarized
app="$notarized/Mouse Configurator.app"
zip="build/dist/Mouse-Configurator-$version.zip"
[[ -e $archive || -e $notarized || -e $zip ]] && { print -u2 "Move build/Archive and $zip out of the way first."; exit 1 }

xcodegen generate --quiet
# The archive is signed for development; the export re-signs it with Developer ID.
xcodebuild archive -project MouseConfigurator.xcodeproj -scheme MouseConfigurator -configuration Release \
    -derivedDataPath build/ReleaseBuild -clonedSourcePackagesDirPath build/SourcePackages -archivePath $archive \
    "CODE_SIGN_IDENTITY=Apple Development" -quiet
xcodebuild -exportArchive -archivePath $archive -exportOptionsPlist Config/ExportOptions.plist \
    -exportPath build/Archive/Upload -allowProvisioningUpdates -quiet

print "Waiting for notarization (usually a few minutes)"
for attempt in {1..40}; do
    sleep 30
    output=$(xcodebuild -exportNotarizedApp -archivePath $archive -exportPath $notarized 2>&1) && break
    [[ $output == *"is processing"* ]] || { print -u2 $output; exit 1 }
    (( attempt == 40 )) && { print -u2 "Notarization did not finish within 20 minutes."; exit 1 }
done

spctl --assess --type execute "$app"
mkdir -p build/dist
ditto -c -k --sequesterRsrc --keepParent "$app" "$zip"
print "Release: $zip"
