#!/usr/bin/env bash
#
# build-corpus.sh: download and convert the Demo Corpus media into library/.
#
# Run it on an empty library/ to rebuild from scratch, then author the database
# with Shisho itself (see "Authoring" in README.md). Upstream files
# are cached in .downloads/ (gitignored) so a re-run only redoes conversions.
# Shisho reorganizes library/ on the first scan, so the layout written here is
# only the starting point: one directory per Book.
#
# Requirements: bash 4+, curl, git, ffmpeg with libfdk_aac and libmp3lame, ImageMagick 7
# (magick), calibre (ebook-convert, ebook-meta), zip, bsdtar built with RAR support (macOS
# and most Linux distributions), and for Standard Ebooks' tools a Python 3.14 from 3.14.4 on
# (3.15 fails on the Kindle build) and the cairo library (Homebrew cairo on macOS).
#
# Every source and its license basis is recorded in CORPUS.md. Keep the two in
# sync when adding or replacing a work.

set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

UA="shisho-demo-corpus (https://github.com/shishobooks/demo-corpus)"
DL=.downloads
LIB=${LIB:-library}

# Comic pages are downscaled to this longest edge and JPEG quality.
PAGE_MAX_PX=1600
PAGE_QUALITY=80
# Old newsprint scans compress well; a lower quality keeps each issue small.
SCAN_QUALITY=70

# Audio re-encode settings for the M4B audiobooks (HE-AAC, mono).
AUDIO_BITRATE=24k
# MP3 re-encode settings for the multi-Track audiobook (mono).
MP3_BITRATE=32k
MP3_SAMPLE_RATE=22050
# How much of the silence at the end of each MP3 Track is kept. LibriVox
# ends every section with several seconds of it, which would play as a
# pause at each Track boundary.
MP3_TAIL_SILENCE=1

mkdir -p "$DL" "$LIB"

log() { printf '%s\n' "$*" >&2; }

# fetch <url> <cache path>
fetch() {
  local url=$1 dest=$2
  if [ -s "$dest" ]; then
    log "cached   $dest"
    return
  fi
  log "download $url"
  mkdir -p "$(dirname "$dest")"
  curl -fL --retry 3 --retry-delay 5 -A "$UA" -o "$dest.part" "$url"
  # A site that answers a download with a web page (a sign-in or a human
  # check) would otherwise be cached as the file and break every later run.
  if LC_ALL=C grep -qia '<html' < <(head -c 512 "$dest.part"); then
    rm -f "$dest.part"
    log "error    $url returned a web page instead of the file"
    return 1
  fi
  mv "$dest.part" "$dest"
}

# place <cache path> <book directory> <file name>: copy an unmodified file in.
place() {
  local src=$1 dir="$LIB/$2" name=$3
  mkdir -p "$dir"
  if [ -e "$dir/$name" ]; then
    log "exists   $dir/$name"
  else
    cp "$src" "$dir/$name"
    log "placed   $dir/$name"
  fi
}

# write_comicinfo <dir> <title> <series> <number> <year> <month> <day> <writer> <publisher> <web> <summary>
write_comicinfo() {
  local dir=$1 title=$2 series=$3 number=$4 year=$5 month=$6 day=$7 writer=$8 publisher=$9 web=${10} summary=${11}
  local count
  count=$(find "$dir" -maxdepth 1 -name '*.jpg' | wc -l | tr -d ' ')
  cat > "$dir/ComicInfo.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<ComicInfo xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:xsd="http://www.w3.org/2001/XMLSchema">
  <Title>$(xml_escape "$title")</Title>
  <Series>$(xml_escape "$series")</Series>
  <Number>$number</Number>
  <Summary>$(xml_escape "$summary")</Summary>
  <Year>$year</Year>
  <Month>$month</Month>
  <Day>$day</Day>
$(creator_tags "$writer")
  <Publisher>$(xml_escape "$publisher")</Publisher>
  <Web>$web</Web>
  <PageCount>$count</PageCount>
  <LanguageISO>en</LanguageISO>
</ComicInfo>
XML
}

# creator_tags <name>: Writer and Penciller elements, omitted when unknown.
creator_tags() {
  if [ -n "$1" ]; then
    printf '  <Writer>%s</Writer>\n  <Penciller>%s</Penciller>\n' "$(xml_escape "$1")" "$(xml_escape "$1")"
  fi
}

xml_escape() {
  local s=$1
  s=${s//&/&amp;}
  s=${s//</&lt;}
  s=${s//>/&gt;}
  s=${s//\"/&quot;}
  printf '%s' "$s"
}

# pack_cbz <staging dir> <book directory> <file name>
pack_cbz() {
  local staging=$1 dir="$LIB/$2" name=$3
  mkdir -p "$dir"
  if [ -e "$dir/$name" ]; then
    log "exists   $dir/$name"
    return
  fi
  (cd "$staging" && rm -f out.cbz && zip -q -X -r out.cbz ComicInfo.xml ./*.jpg)
  mv "$staging/out.cbz" "$dir/$name"
  log "packed   $dir/$name"
}

# downscale <input image> <output jpg> [quality]
downscale() {
  magick "$1" -auto-orient -strip -resize "${PAGE_MAX_PX}x${PAGE_MAX_PX}>" -quality "${3:-$PAGE_QUALITY}" "$2"
}

# ---------------------------------------------------------------------------
# EPUB and PDF, used unmodified
# ---------------------------------------------------------------------------

# Open Advice (CC BY-SA 3.0). The official site is HTTP only.
fetch "http://open-advice.org/Open-Advice.epub" "$DL/open-advice/Open-Advice.epub"
fetch "http://open-advice.org/Open-Advice.pdf" "$DL/open-advice/Open-Advice.pdf"
place "$DL/open-advice/Open-Advice.epub" "Open Advice" "Open Advice.epub"
place "$DL/open-advice/Open-Advice.pdf" "Open Advice" "Open Advice.pdf"

# Software Engineering: Standing on the Shoulders of Giants, release 1.0b16
# (CC BY-SA 4.0 prose, MIT code).
SWE_RELEASE="https://github.com/tghastings/open-swe-book/releases/download/1.0b16"
fetch "$SWE_RELEASE/swebook-generic.epub" "$DL/open-swe-book/swebook-generic.epub"
fetch "$SWE_RELEASE/swebook-generic.pdf" "$DL/open-swe-book/swebook-generic.pdf"
place "$DL/open-swe-book/swebook-generic.epub" "Software Engineering - Standing on the Shoulders of Giants" "Software Engineering - Standing on the Shoulders of Giants.epub"
place "$DL/open-swe-book/swebook-generic.pdf" "Software Engineering - Standing on the Shoulders of Giants" "Software Engineering - Standing on the Shoulders of Giants.pdf"

# Made with Creative Commons (CC BY-SA 4.0).
fetch "https://creativecommons.org/wp-content/uploads/2017/04/made-with-cc.pdf" "$DL/made-with-cc/made-with-cc.pdf"
place "$DL/made-with-cc/made-with-cc.pdf" "Made with Creative Commons" "Made with Creative Commons.pdf"

# Standard Ebooks editions (CC0 for the edition; underlying works public domain).
# standardebooks.org answers scripted downloads with a human check, so each
# edition is built from its source repository at a pinned commit with Standard
# Ebooks' own tools, the way the site builds its downloads.
#
# The tools are installed into .downloads/ on first use, at the versions in
# se-constraints.txt. SE_PYTHON picks the Python (see Requirements above).
SE_TOOLS_VERSION=4.1.2
SE_TOOLS_ID="standardebooks==$SE_TOOLS_VERSION constraints $(cksum < se-constraints.txt)"
SE_PYTHON=${SE_PYTHON:-$(command -v python3.14 || echo python3)}
SE_VENV="$DL/standardebooks/tools"
# EBOOK_CONVERT defaults to ebook-convert on PATH, then the macOS calibre.app
# binary, which calibre does not put on PATH.
EBOOK_CONVERT=${EBOOK_CONVERT:-$(command -v ebook-convert || echo /Applications/calibre.app/Contents/MacOS/ebook-convert)}

# se_python_ok <python>: whether a Python can run the builds.
se_python_ok() {
  "$1" -c 'import sys; sys.exit(not (3, 14, 4) <= sys.version_info[:3] < (3, 15))' 2>/dev/null
}

# se <arguments>: run Standard Ebooks' se command. The install is redone when
# its Python no longer qualifies or the versions it was made with change.
se() {
  if [ ! -x "$SE_VENV/bin/se" ] || ! se_python_ok "$SE_VENV/bin/python" ||
    [ "$(cat "$SE_VENV/.installed" 2>/dev/null)" != "$SE_TOOLS_ID" ]; then
    if ! se_python_ok "$SE_PYTHON"; then
      log "error    $SE_PYTHON is not Python 3.14.4 or a later 3.14; set SE_PYTHON to one"
      return 1
    fi
    log "install  standardebooks $SE_TOOLS_VERSION with $SE_PYTHON"
    "$SE_PYTHON" -m venv --clear "$SE_VENV"
    "$SE_VENV/bin/pip" install --quiet --disable-pip-version-check \
      -c se-constraints.txt "standardebooks==$SE_TOOLS_VERSION"
    echo "$SE_TOOLS_ID" > "$SE_VENV/.installed"
  fi
  # On macOS the SVG renderer finds Homebrew's cairo only through the
  # fallback library path. The Kindle build runs ebook-convert from PATH, so
  # EBOOK_CONVERT's directory goes first unless PATH already finds that one.
  local path=$PATH
  [ "$(command -v ebook-convert)" = "$(command -v "$EBOOK_CONVERT")" ] || path="$(dirname "$EBOOK_CONVERT"):$PATH"
  DYLD_FALLBACK_LIBRARY_PATH="/opt/homebrew/lib:/usr/local/lib${DYLD_FALLBACK_LIBRARY_PATH:+:$DYLD_FALLBACK_LIBRARY_PATH}" \
    PATH="$path" "$SE_VENV/bin/se" "$@"
}

# se_build <repository> <commit> <epub|azw3>: build a Standard Ebooks edition
# into the cache as $DL/standardebooks/<repository>.<epub|azw3>. The EPUB is
# the one the site offers as "compatible". A cached build is reused only if
# its .source file names the same commit and tools, so a new pin rebuilds it.
# The source is a git checkout, not an archive, because se stamps the edition
# with the commit it finds there (its modified date, version, and colophon),
# and outside a checkout it would find this repository's.
se_build() {
  local repo=$1 sha=$2 ext=$3
  local out="$DL/standardebooks/$repo.$ext" src="$DL/standardebooks/src/$repo"
  local stamp="$sha $SE_TOOLS_ID"
  if [ -s "$out" ] && [ "$(cat "$out.source" 2>/dev/null)" = "$stamp" ]; then
    log "cached   $out"
    return
  fi
  log "fetch    standardebooks/$repo at $sha"
  rm -rf "$src" "$src.build"
  local kindle=
  [ "$ext" = azw3 ] && kindle=--kindle
  (
    # Variables such as GIT_DIR, exported when this runs from a git hook or
    # `git rebase -x`, would point git and se at this repository instead. The
    # user's and system git config are skipped too, so no hook they define
    # runs on the checkout.
    local vars
    vars=$(git rev-parse --local-env-vars)
    unset $vars
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
    git init -q --template= "$src"
    git -C "$src" fetch -q --depth 1 "https://github.com/standardebooks/$repo.git" "$sha"
    git -C "$src" -c advice.detachedHead=false checkout -q FETCH_HEAD
    se build ${kindle:+"$kindle"} --output-dir "$src.build" "$src"
  )
  # The old stamp goes first, so an interruption cannot leave it on the new build.
  rm -f "$out.source"
  mv "$src.build/$repo.$ext" "$out"
  echo "$stamp" > "$out.source"
  rm -rf "$src" "$src.build"
  log "built    $out"
}

se_build l-frank-baum_the-wonderful-wizard-of-oz d302aeba0373fcef5224c12e36728c477f22fbb8 epub
se_build l-frank-baum_the-marvelous-land-of-oz 838b206502e9d535871f3475001ca83ec54d2329 epub
se_build oscar-wilde_the-importance-of-being-earnest 4be5d9a1ff2fb28166a2e48fa06e06f855f91cd2 epub
se_build charles-dickens_a-christmas-carol c869b75c7c9c89bb5dcc26cfea1f819dd57709f2 epub
place "$DL/standardebooks/l-frank-baum_the-wonderful-wizard-of-oz.epub" "The Wonderful Wizard of Oz" "The Wonderful Wizard of Oz.epub"
place "$DL/standardebooks/l-frank-baum_the-marvelous-land-of-oz.epub" "The Marvelous Land of Oz" "The Marvelous Land of Oz.epub"
place "$DL/standardebooks/oscar-wilde_the-importance-of-being-earnest.epub" "The Importance of Being Earnest" "The Importance of Being Earnest.epub"
place "$DL/standardebooks/charles-dickens_a-christmas-carol.epub" "A Christmas Carol" "A Christmas Carol.epub"

# ---------------------------------------------------------------------------
# AZW3 and MOBI from Standard Ebooks editions
# ---------------------------------------------------------------------------

# Alice's Adventures in Wonderland, illustrated by John Tenniel: Standard
# Ebooks' own Kindle build of its edition, used unmodified.
se_build lewis-carroll_alices-adventures-in-wonderland_john-tenniel 22e95777836f210049106f953983af7fc13cf40a azw3
place "$DL/standardebooks/lewis-carroll_alices-adventures-in-wonderland_john-tenniel.azw3" "Alice's Adventures in Wonderland" "Alice's Adventures in Wonderland.azw3"

# Frankenstein. Standard Ebooks publishes no MOBI, so its EPUB is
# converted to a plain Mobipocket (MOBI6) file, the format every Kindle reads.
se_build mary-shelley_frankenstein ada1de28360d7392f761c68af9fea2bc9bb4f3a5 epub
FRANKENSTEIN_OUT="$LIB/Frankenstein/Frankenstein.mobi"
if [ -e "$FRANKENSTEIN_OUT" ]; then
  log "exists   $FRANKENSTEIN_OUT"
else
  mkdir -p "$(dirname "$FRANKENSTEIN_OUT")"
  "$EBOOK_CONVERT" "$DL/standardebooks/mary-shelley_frankenstein.epub" "$FRANKENSTEIN_OUT.part.mobi" \
    --mobi-file-type old --output-profile kindle >/dev/null
  mv "$FRANKENSTEIN_OUT.part.mobi" "$FRANKENSTEIN_OUT"
  log "converted $FRANKENSTEIN_OUT"
fi

# ---------------------------------------------------------------------------
# M4B audiobooks from LibriVox
# ---------------------------------------------------------------------------

# The Velveteen Rabbit, read by Marlo Dianne. Small enough to keep unmodified.
fetch "https://archive.org/download/velveteen_rabbit_librivox/velveteen_rabbit_librivox.m4b" \
  "$DL/librivox/velveteen_rabbit_librivox.m4b"
place "$DL/librivox/velveteen_rabbit_librivox.m4b" "The Velveteen Rabbit" "The Velveteen Rabbit.m4b"

# The Wonderful Wizard of Oz, 2007 solo reading by J. Hall (3 h 45 min).
# Re-encoded from the 48 kbps stereo original to 24 kbps HE-AAC mono to
# fit the corpus size target. Chapters, tags, and the cover are carried over.
fetch "https://archive.org/download/wizard_of_oz/WonderfulWizardOfOz-48kb_librivox.m4b" \
  "$DL/librivox/WonderfulWizardOfOz-48kb_librivox.m4b"
OZ_OUT="$LIB/The Wonderful Wizard of Oz/The Wonderful Wizard of Oz.m4b"
if [ -e "$OZ_OUT" ]; then
  log "exists   $OZ_OUT"
else
  mkdir -p "$(dirname "$OZ_OUT")"
  ffmpeg -hide_banner -loglevel error -y \
    -i "$DL/librivox/WonderfulWizardOfOz-48kb_librivox.m4b" \
    -map 0:a:0 -map 0:v? -map_metadata 0 -map_chapters 0 \
    -c:a libfdk_aac -profile:a aac_he -ac 1 -b:a "$AUDIO_BITRATE" \
    -c:v copy -disposition:v attached_pic \
    -movflags +faststart -f ipod "$OZ_OUT.part.m4b"
  mv "$OZ_OUT.part.m4b" "$OZ_OUT"
  log "encoded  $OZ_OUT"
fi

# LibriVox recordings of works already in the corpus, each a second File of
# its Book. Re-encoded from 64 kbps AAC to 24 kbps HE-AAC mono like Oz. The
# original tags are dropped (a stray genre or description would land on the
# curated Book) for the title, author, and readers, which Shisho reads as
# narrators from the composer tag. The chapters keep their titles, without
# the "01 - " numbering some recordings put in front. The recordings have no
# art, so each gets its Book's Standard Ebooks cover, taken from the ebook and
# downscaled.
EBOOK_META=${EBOOK_META:-$(command -v ebook-meta || echo /Applications/calibre.app/Contents/MacOS/ebook-meta)}

# encode_librivox <archive.org item/file> <dir> <title> <author> <readers> <ebook with the cover>
encode_librivox() {
  local item=$1 dir="$LIB/$2" title=$3 author=$4 readers=$5 ebook=$6
  local src="$DL/librivox/${item#*/}" out="$LIB/$2/$3.m4b" art="$DL/librivox/${item%%/*}.cover.jpg"
  fetch "https://archive.org/download/$item" "$src"
  if [ -e "$out" ]; then
    log "exists   $out"
    return
  fi
  mkdir -p "$dir"
  "$EBOOK_META" "$ebook" --get-cover="$art.full.jpg" >/dev/null
  magick "$art.full.jpg" -resize '800x800>' -quality 80 "$art"
  # Chapters come from an ffmetadata copy of the source with its global tags
  # left out. Dropping the source's metadata with -map_metadata -1 would drop
  # the chapter titles with it.
  local chapters="$DL/librivox/${item%%/*}.chapters.txt"
  ffmpeg -nostdin -hide_banner -loglevel error -y -i "$src" -f ffmetadata "$chapters.full"
  { echo ';FFMETADATA1'; sed -n '/^\[CHAPTER\]/,$p' "$chapters.full" | sed -E 's/^title=[0-9]+ - /title=/'; } > "$chapters"
  ffmpeg -nostdin -hide_banner -loglevel error -y -i "$src" -i "$art" -i "$chapters" \
    -map 0:a:0 -map 1:v:0 -map_metadata 2 -map_chapters 2 \
    -metadata title="$title" -metadata album="$title" -metadata artist="$author" \
    -metadata album_artist="$author" -metadata composer="$readers" \
    -c:a libfdk_aac -profile:a aac_he -ac 1 -b:a "$AUDIO_BITRATE" \
    -c:v copy -disposition:v attached_pic \
    -movflags +faststart -f ipod "$out.part.m4b"
  mv "$out.part.m4b" "$out"
  log "encoded  $out"
}

# A full-cast dramatic reading (1 h 48 min).
encode_librivox earnest_0805_librivox/ImportanceOfBeingEarnestV2_librivox.m4b \
  "The Importance of Being Earnest" "The Importance of Being Earnest" "Oscar Wilde" \
  "Hans-Stefan Ducharme, Simon Ferland, Toby Paradis, Sarah A. Farnham, Nyssa Gatcombe, Rebecca Bailey, Eileen Nadeau" \
  "$DL/standardebooks/oscar-wilde_the-importance-of-being-earnest.epub"
# Read by Jeff Robinson (2 h 39 min).
encode_librivox christmascarol_1012_librivox/ChristmasCarolV3_librivox.m4b \
  "A Christmas Carol" "A Christmas Carol" "Charles Dickens" "Jeff Robinson" \
  "$DL/standardebooks/charles-dickens_a-christmas-carol.epub"
# Read by Eric Leach (2 h 31 min). The title keeps the curly apostrophe of the
# Standard Ebooks title, which the Book uses, so the File name matches it. The
# directory is the AZW3's, so both land in one Book.
encode_librivox alices_adventures_1005_librivox/AlicesAdventuresInWonderlandV5_librivox.m4b \
  "Alice's Adventures in Wonderland" "Alice’s Adventures in Wonderland" "Lewis Carroll" "Eric Leach" \
  "$DL/standardebooks/lewis-carroll_alices-adventures-in-wonderland_john-tenniel.azw3"

# ---------------------------------------------------------------------------
# Multi-Track MP3 audiobook from LibriVox
# ---------------------------------------------------------------------------

# The Happy Prince and Other Tales (version 3), read by Phil Chenevert
# (1 h 51 min), published by LibriVox as one MP3 per story. Shisho scans the
# five into one MP3 File of five Tracks, with one chapter per Track named by
# its title tag. Each is re-encoded from 128 kbps to 32 kbps mono MP3 to keep
# the corpus small, with the silence at its end cut down to MP3_TAIL_SILENCE
# seconds so the story that follows comes in without a long pause. The
# original tags are replaced (their titles carry the
# section number) with the story title, the book title, the author, the
# reader as composer (Shisho's MP3 narrator tag), and the track number, and
# LibriVox's cover art is embedded in each.
HP_ITEM="https://archive.org/download/thehappyprinceandothertales_1411_librivox"
HP_DL="$DL/librivox/happyprince"
HP_BOOK="The Happy Prince and Other Tales"
HP_STORIES=("The Happy Prince" "The Nightingale and the Rose" "The Selfish Giant" "The Devoted Friend" "The Remarkable Rocket")
HP_OUT="$LIB/$HP_BOOK"
if [ -e "$HP_OUT" ]; then
  log "exists   $HP_OUT"
else
  fetch "$HP_ITEM/happy_prince_and_other_tales_1411.jpg" "$HP_DL/happy_prince_and_other_tales_1411.jpg"
  # Tracks are encoded into a staging directory and moved into library/ in
  # one step, so a running instance's library monitor imports all five at once.
  # The move is one rename only while .downloads/ and LIB share a filesystem.
  HP_STAGING="$DL/librivox/happyprince-staging"
  rm -rf "$HP_STAGING"
  mkdir -p "$HP_STAGING"
  for i in "${!HP_STORIES[@]}"; do
    n=$(printf '%02d' $((i + 1)))
    story=${HP_STORIES[$i]}
    fetch "$HP_ITEM/thehappyprinceandothertales_${n}_wilde_128kb.mp3" "$HP_DL/thehappyprinceandothertales_${n}_wilde_128kb.mp3"
    ffmpeg -nostdin -hide_banner -loglevel error -y \
      -i "$HP_DL/thehappyprinceandothertales_${n}_wilde_128kb.mp3" -i "$HP_DL/happy_prince_and_other_tales_1411.jpg" \
      -map 0:a:0 -map 1:v:0 -map_metadata -1 \
      -af "areverse,silenceremove=start_periods=1:start_threshold=-50dB:start_silence=$MP3_TAIL_SILENCE,areverse" \
      -metadata title="$story" -metadata album="$HP_BOOK" -metadata artist="Oscar Wilde" \
      -metadata album_artist="Oscar Wilde" -metadata composer="Phil Chenevert" \
      -metadata track="$((i + 1))/${#HP_STORIES[@]}" \
      -c:a libmp3lame -ac 1 -ar "$MP3_SAMPLE_RATE" -b:a "$MP3_BITRATE" \
      -c:v copy -disposition:v attached_pic -metadata:s:v comment="Cover (front)" \
      -id3v2_version 3 -f mp3 "$HP_STAGING/$n - $story.mp3"
    log "encoded  $HP_STAGING/$n - $story.mp3"
  done
  mkdir -p "$LIB"
  mv "$HP_STAGING" "$HP_OUT"
  log "placed   $HP_OUT"
fi

# ---------------------------------------------------------------------------
# Pepper&Carrot by David Revoy (CC BY 4.0): English page images packed into CBZ
# ---------------------------------------------------------------------------

PC_CREDIT="Pepper&Carrot by David Revoy, https://www.peppercarrot.com, CC BY 4.0. Pages downscaled and packed into CBZ for the Shisho demo."

# The page-zero header of each episode is a wide title banner, which makes a
# poor portrait cover. build_cover composes one: the episode's own lettering
# on a white band above a 4:5 crop of a text-free panel, at 2:3 overall. It
# becomes the first page of the CBZ, which is where Shisho reads a comic's
# cover from (CBZ covers cannot be replaced by upload).
#
# build_cover <episode number> <slug> <page> <crop WxH+X+Y> <output jpg>
build_cover() {
  local ep=$1 slug=$2 page=$3 crop=$4 out=$5
  local base="https://www.peppercarrot.com/0_sources/$slug/hi-res"
  local gfx="$DL/peppercarrot/ep$ep/gfx-E${ep}P${page}.jpg"
  local staging="$DL/peppercarrot/ep$ep-cover"
  fetch "$base/gfx-only/gfx_Pepper-and-Carrot_by-David-Revoy_E${ep}P${page}.jpg" "$gfx"
  rm -rf "$staging"
  mkdir -p "$staging"
  magick "$DL/peppercarrot/ep$ep/E${ep}P00.jpg" -trim +repage -resize 1040x220 \
    -background white -gravity center -extent 1200x300 "$staging/header.png"
  magick "$gfx" -crop "$crop" +repage -resize 1200x1500^ -gravity center -extent 1200x1500 "$staging/art.jpg"
  magick "$staging/header.png" "$staging/art.jpg" -append -strip -quality 88 "$out"
  rm -rf "$staging"
}

# build_peppercarrot <episode number> <slug> <title> <last page> <year> <month> <day> <cover page> <cover crop>
build_peppercarrot() {
  local ep=$1 slug=$2 title=$3 last=$4 year=$5 month=$6 day=$7 cover_page=$8 cover_crop=$9
  local base="https://www.peppercarrot.com/0_sources/$slug/hi-res"
  local staging="$DL/peppercarrot/ep$ep-staging"
  local page
  local cbz="$LIB/Pepper and Carrot/Episode $ep - $title/Pepper and Carrot - Episode $ep - $title.cbz"
  if [ -e "$cbz" ]; then
    log "exists   Pepper and Carrot episode $ep"
    return
  fi
  rm -rf "$staging"
  mkdir -p "$staging"
  for page in $(seq -f '%02g' 0 "$last"); do
    fetch "$base/en_Pepper-and-Carrot_by-David-Revoy_E${ep}P${page}.jpg" "$DL/peppercarrot/ep$ep/E${ep}P${page}.jpg"
    downscale "$DL/peppercarrot/ep$ep/E${ep}P${page}.jpg" "$staging/P${page}.jpg"
  done
  # "000-cover" sorts before "P00" inside the archive, so it is page one.
  build_cover "$ep" "$slug" "$cover_page" "$cover_crop" "$staging/000-cover.jpg"
  write_comicinfo "$staging" "$title" "Pepper&Carrot" "$ep" "$year" "$month" "$day" "David Revoy" "David Revoy" \
    "https://www.peppercarrot.com/en/webcomic/$slug.html" "$PC_CREDIT"
  pack_cbz "$staging" "Pepper and Carrot/Episode $ep - $title" "Pepper and Carrot - Episode $ep - $title.cbz"
  rm -rf "$staging"
}

# Cover panels: episode 24 uses the library scene at the top of page 5 (the
# site's own thumbnail for the episode); episode 25 uses the big panel on page 7.
build_peppercarrot 24 "ep24_The-Unity-Tree" "The Unity Tree" 8 2017 12 15 05 "1106x1382+900+0"
build_peppercarrot 25 "ep25_There-are-no-Shortcuts" "There are no Shortcuts" 10 2018 5 28 07 "1135x1418+673+1134"

# ---------------------------------------------------------------------------
# Planet Comics (Fiction House, 1940), United States public domain
# ---------------------------------------------------------------------------

PLANET_ITEM="https://archive.org/download/planet-comics-011-gm-removed-cbpop"
PLANET_CREDIT="Planet Comics, Fiction House, 1940. United States public domain (copyright not renewed). Scans from archive.org, downscaled and repacked for the Shisho demo."

# build_planet <issue number> <archive file name> <year> <month>
build_planet() {
  local issue=$1 remote=$2 year=$3 month=$4
  local padded
  padded=$(printf '%02d' "$issue")
  local archive="$DL/planet-comics/$remote"
  local extracted="$DL/planet-comics/issue-$padded-extracted"
  local staging="$DL/planet-comics/issue-$padded-staging"
  if [ -e "$LIB/Planet Comics/Planet Comics $padded/Planet Comics $padded.cbz" ]; then
    log "exists   Planet Comics $padded"
    return
  fi
  fetch "$PLANET_ITEM/$remote" "$archive"
  rm -rf "$extracted" "$staging"
  mkdir -p "$extracted" "$staging"
  bsdtar -xf "$archive" -C "$extracted"
  local n=0 img
  while IFS= read -r img; do
    n=$((n + 1))
    downscale "$img" "$staging/$(printf '%03d' "$n").jpg" "$SCAN_QUALITY"
  done < <(find "$extracted" -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) | sort)
  write_comicinfo "$staging" "Planet Comics #$issue" "Planet Comics" "$issue" "$year" "$month" 1 "" "Fiction House" \
    "https://archive.org/details/planet-comics-011-gm-removed-cbpop" "$PLANET_CREDIT"
  pack_cbz "$staging" "Planet Comics/Planet Comics $padded" "Planet Comics $padded.cbz"
  rm -rf "$extracted" "$staging"
}

build_planet 1 "Planet_Comics_01__c2c.cbr" 1940 1
build_planet 3 "Planet_Comics_003_JVJon.cbr" 1940 3
build_planet 5 "Planet_Comics__05__paper__68pg_c2c.cbr" 1940 5

log ""
log "Corpus size:"
du -sh "$LIB" >&2
