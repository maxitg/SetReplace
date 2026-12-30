#!/usr/bin/env bash
set -eo pipefail

scriptDir=$(cd "$(dirname "$0")" && pwd)
setReplaceRoot=$(dirname "${scriptDir}")
cd "${setReplaceRoot}"

# Obtain requested architectures

os=$(uname -s)
machine=$(uname -m)

if [[ -n $1 ]]; then
  arch="$1"
else
  arch="${machine}"
fi

if [[ ${os} != "Darwin" && ${arch} != "${machine}" ]]; then
  echo "Building for ${arch} on ${machine} is only supported on macOS"
  exit 1
fi

# Set the platform-specific names

if [[ ${os} == "Darwin" && ${arch} == "arm64" ]]; then
  cmakeArchitectureArg="-DCMAKE_OSX_ARCHITECTURES=arm64"
  libraryResourcesDirName=MacOSX-ARM64
  libraryExtension=dylib
elif [[ ${os} == "Darwin" && ${arch} == "x86_64" ]]; then
  cmakeArchitectureArg="-DCMAKE_OSX_ARCHITECTURES=x86_64"
  libraryResourcesDirName=MacOSX-x86-64
  libraryExtension=dylib
elif [[ ${os} == "Linux" && ${arch} == "x86_64" ]]; then
  libraryResourcesDirName=Linux-x86-64
  libraryExtension=so
elif [[ ${os} == "Linux" && ${arch} == "aarch64" ]]; then
  libraryResourcesDirName=Linux-ARM64
  libraryExtension=so
elif [[ ${os} =~ ^(MINGW|MSYS|CYGWIN) && ${machine} == "x86_64" ]]; then # Windows
  libraryResourcesDirName=Windows-x86-64
  libraryExtension=dll
else
  echo "Operating system unsupported: ${os} ${arch}"
  exit 1
fi

libraryDir=LibraryResources/${libraryResourcesDirName}
echo "LibraryResources directory: ${setReplaceRoot}/${libraryDir}"
echo "Library extension: ${libraryExtension}"

# Compute the source hash

sourceFiles="$(ls libSetReplace/*pp libSetReplace/WolframHeaders/*.h CMakeLists.txt cmake/* \
  scripts/buildLibraryResources.sh)"

if shaTool=$(command -v shasum); then
  echo "Using SHA tool: ${shaTool}"
  sha=$(
    {
      for fileToHash in ${sourceFiles}; do
        shasum -a 256 "${fileToHash}"
      done
      echo "${os}"
      echo "${arch}"
    } | shasum -a 256 | cut -d\  -f1
  )
elif [[ ${libraryExtension} == "dll" ]] && shaTool=$(command -v certutil); then # there is another certutil in macOS
  echo "Using SHA tool: ${shaTool}"
  {
    for fileToHash in ${sourceFiles}; do
      fileHash=$(certutil -hashfile "${fileToHash}" SHA256 | findstr -v "hash")
      echo "${fileHash}" "${fileToHash}"
    done
    echo "${os}"
    echo "${arch}"
  } >"${TEMP}"/libSetReplaceFilesToHash
  sha=$(certutil -hashfile "${TEMP}"/libSetReplaceFilesToHash SHA256 | findstr -v "hash")
else
  echo "Could not find SHA utility"
  exit 1
fi

shortSHA=$(echo "${sha}" | cut -c 1-13)
echo "libSetReplace sources hash: ${shortSHA}"

# Build the library, in a directory for each LibraryResources directory. macOS builds both architectures in one
# checkout, and in a shared directory, make could keep an object file of the other architecture that looks up to date.

buildDir=build/${libraryResourcesDirName}
mkdir -p "${buildDir}"
cd "${buildDir}"
cmake ../.. -DSET_REPLACE_ENABLE_ALLWARNINGS=ON -DBUILD_SHARED_LIBS=ON -DCMAKE_BUILD_TYPE=Release \
  ${cmakeArchitectureArg:+"${cmakeArchitectureArg}"}
cmake --build . --config Release # Needed for multi-config generators
cd ../..

# Find the compiled library

compiledLibrary=${buildDir}/libSetReplace.${libraryExtension}
if [[ ! -f ${compiledLibrary} ]]; then
  compiledLibrary=${buildDir}/Release/SetReplace.${libraryExtension}
fi

if [[ ! -f ${compiledLibrary} ]]; then
  echo "Could not find compiled library"
  exit 1
fi

echo "Found compiled library at ${setReplaceRoot}/${compiledLibrary}"

# Check that the library exports the LibraryLink functions, for the right architecture on macOS. The macOS linker leaves
# out an object file of the wrong architecture with only a warning, and then the library loads, but has no functions.
# Windows is not checked, as its shell has no nm.

if [[ ${libraryExtension} != "dll" ]]; then
  if [[ ${libraryExtension} == "dylib" ]]; then
    nmOptions=(-gU -arch "${arch}")
  else
    nmOptions=(-D --defined-only)
  fi
  exportedSymbols=$(nm "${nmOptions[@]}" "${compiledLibrary}")
  if ! grep -Eq " _?WolframLibrary_initialize$" <<<"${exportedSymbols}"; then
    echo "The compiled library does not export WolframLibrary_initialize"
    exit 1
  fi
fi

# Copy the library to LibraryResources

mkdir -p "${libraryDir}"
libraryDestination=${libraryDir}/libSetReplace-${shortSHA}.${libraryExtension}
echo "Copying the library to ${setReplaceRoot}/${libraryDestination}"
cp "${compiledLibrary}" "${libraryDestination}"

metadataDestination=${libraryDir}/libSetReplaceBuildInfo.json
echo "Writing metadata to ${setReplaceRoot}/${metadataDestination}"
buildTime=$(date -u "+[%-Y, %-m, %-d, %-H, %-M, %-S]")
echo "\
{
  \"LibraryFileName\": \"libSetReplace-${shortSHA}.${libraryExtension}\",
  \"LibraryBuildTime\": ${buildTime},
  \"LibrarySourceHash\": \"${shortSHA}\"
}" >"${metadataDestination}"

cat "${metadataDestination}"
echo "Build done"
