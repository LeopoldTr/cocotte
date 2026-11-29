# Flutter ≥ 3.47 (material_ui) avec le SDK Android : l'image cirruslabs n'a pas de tag 3.47, on en part et on avance le SDK
FROM ghcr.io/cirruslabs/flutter:3.44.0
RUN cd /sdks/flutter && git fetch --depth 1 origin tag 3.47.5 && git checkout -q 3.47.5 && flutter --version && flutter precache --android
