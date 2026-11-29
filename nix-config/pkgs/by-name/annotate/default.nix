{ lib, stdenvNoCC, fetchzip }:
# epilande/Annotate — keyboard-driven screen annotation (draw on screen).
# Prebuilt, signed app from the GitHub release.
stdenvNoCC.mkDerivation rec {
  pname = "annotate";
  version = "1.8.0";

  src = fetchzip {
    url = "https://github.com/epilande/Annotate/releases/download/v${version}/Annotate-${version}.zip";
    hash = "sha256-2mSqmPEWVD7zH45N88VXM6XTBijuJ61lS7OsZ4TpTws=";
    stripRoot = false;
  };

  # Leave the bundle byte-for-byte intact so its code signature stays valid.
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/Applications
    cp -R Annotate.app $out/Applications/
    runHook postInstall
  '';

  meta = {
    description = "Keyboard-driven screen annotation tool for macOS";
    homepage = "https://github.com/epilande/Annotate";
    license = lib.licenses.mit;
    platforms = lib.platforms.darwin;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
