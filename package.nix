{
  lib,
  stdenv,
  makeWrapper,
  pkgs,
  scripts ? [ ],
  displayServer ? "both",
  manPages ? true,
}:

let
  # Helper to conditionally include deps based on display server
  x11Deps = deps: if displayServer == "x11" || displayServer == "both" then deps else [ ];
  waylandDeps = deps: if displayServer == "wayland" || displayServer == "both" then deps else [ ];

  # didyoumean 1.1.4 vendors wl-clipboard-rs 0.4.1, which newer rustc rejects
  # (it infers `!` instead of `()`). Drop this once nixpkgs' didyoumean builds
  # again; the sed is a no-op if the code is already fixed.
  didyoumean = pkgs.didyoumean.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      find "$cargoDepsCopy" -path '*/wl-clipboard-rs-0.4.1/src/copy.rs' -exec \
        sed -i 's/let result: Result<_, _> = results/let result: Result<(), _> = results/' {} +
    '';
  });

  scriptDeps = {
    dm-bookman = with pkgs; [ sqlite ];
    dm-colpick = with pkgs; (x11Deps [ xclip ] ++ waylandDeps [ wl-clipboard ]);
    dm-confedit = [ ];
    dm-dictionary = with pkgs; [
      translate-shell
      didyoumean
    ];
    dm-documents = with pkgs; [ zathura ];
    dm-dragdir = with pkgs; [ dragon-drop ];
    dm-dragdrop = with pkgs; [ dragon-drop ];
    dm-eq-profiles = with pkgs; [ easyeffects ];
    dm-hex-language = with pkgs; [ jq ];
    dm-hub = [ ];
    dm-ip =
      with pkgs;
      (
        [
          bind
          iproute2
          jq
        ]
        ++ x11Deps [ xclip ]
        ++ waylandDeps [ wl-clipboard ]
      );
    dm-kill = with pkgs; [ procps ];
    dm-lights = with pkgs; [ brightnessctl ];
    dm-logout = with pkgs; [
      systemd
      libnotify
    ];
    dm-maim =
      with pkgs;
      (
        [
          slop
          xdotool
        ]
        ++ x11Deps [
          maim
          xrandr
          xclip
        ]
      );
    dm-man = with pkgs; [ man-db ];
    dm-music = with pkgs; [
      mpc
      mpd
    ];
    dm-note = with pkgs; (x11Deps [ xclip ] ++ waylandDeps [ wl-clipboard ]);
    dm-notes = [ ];
    dm-pipewire-out-switcher = with pkgs; [
      jq
      pulseaudio
    ];
    dm-radio = with pkgs; [
      mpv
      yt-dlp
    ];
    dm-record = with pkgs; [
      ffmpeg
      pulseaudio
      slop
    ];
    dm-reddit = with pkgs; [ yad ];
    dm-rice = with pkgs; [ gnumake ];
    dm-setbg =
      with pkgs;
      (
        x11Deps [
          xwallpaper
          sxiv
        ]
        ++ waylandDeps [
          swaybg
          imv
        ]
      );
    dm-spam = with pkgs; waylandDeps [ wtype ];
    dm-sounds = with pkgs; [ mpv ];
    dm-special = with pkgs; (x11Deps [ xclip ] ++ waylandDeps [ wl-clipboard ]);
    dm-spellcheck = with pkgs; [ didyoumean ];
    dm-sunsetr = with pkgs; waylandDeps [ sunsetr ];
    dm-translate = with pkgs; [
      jq
      curl
    ];
    dm-usbmount = with pkgs; [ udisks2 ];
    dm-weather = with pkgs; [
      curl
      yad
    ];
    dm-websearch = with pkgs; [ jq ];
    dm-wifi = with pkgs; [ networkmanager ];
    dm-wiki = [ ];
    dm-youtube = with pkgs; [ curl ];
  };

  baseDeps = with pkgs; [
    coreutils
    gnused
    gnugrep
    gawk
    findutils
    bash
    dmenu
    libnotify
  ];

  # If scripts is empty/null, default to all scripts
  selectedScripts = if scripts == [ ] then (builtins.attrNames scriptDeps) else scripts;

  # Collect all dependencies from selected scripts
  selectedScriptDeps = lib.concatMap (name: scriptDeps.${name} or [ ]) selectedScripts;

  finalRuntimeDeps = baseDeps ++ selectedScriptDeps;
in
stdenv.mkDerivation {
  pname = "dmscripts-custom";
  version = "custom";
  src = ./.;

  nativeBuildInputs = [ makeWrapper ];
  dontBuild = true;
  installPhase = ''
    mkdir -p $out/bin $out/share/dmscripts

    # Always install the helper
    cp scripts/_dm-helper.sh $out/bin/

    # Install selected scripts
    ${lib.concatMapStringsSep "\n" (name: "cp scripts/${name} $out/bin/") selectedScripts}

    # Install manpage if enabled
    ${lib.optionalString manPages ''
      mkdir -p $out/share/man/man1
      cp man/dmscripts.1 $out/share/man/man1/
    ''}

    chmod +x $out/bin/*
    cp config/config $out/share/dmscripts/config

    substituteInPlace $out/bin/_dm-helper.sh \
      --replace-fail "/etc/dmscripts/config" "$out/share/dmscripts/config"

    # Need scripts to be able to find the helper
    for script in $out/bin/dm-*;
    do
      substituteInPlace "$script" \
        --replace-fail 'source ./_dm-helper.sh' "source $out/bin/_dm-helper.sh"
    done
  '';
  postFixup = ''
    for script in $out/bin/*;
    do
    # Can't wrap the helper or it'll hit the guard clause
      if [[ "$(basename $script)" != "_dm-helper.sh" ]];
      then
        wrapProgram $script \
          --prefix PATH : ${lib.makeBinPath finalRuntimeDeps}
      fi
    done
  '';
}
