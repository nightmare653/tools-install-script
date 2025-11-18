#!/usr/bin/env bash
# check_recon_binaries.sh
# Checks presence of all binaries referenced in your code (wired tools + AddonTools)

set -euo pipefail

TOOLS=(
  # wired/core tools
  subfinder subdominator httpx subzy amass dnsx httprobe gowitness nmap wappalyzer
  golinkfinder GoLinkFinder waybackurls gau otx hakrawler secret_scanner url_post
  gf regex_flagger disclo hakcheckurl js_secret secret_finder paramspider arjun
  gitleaks whatweb wpscan ffuf summary

  # AddonTools keys / bins
  subdog findomain assetfinder cero certinfo altdns puredns shuffledns massdns
  naabu favinfo favirecon waymore katana gospider uforall cariddi urlfinder
  github-endpoints xurlfind3r xcrawl3r crawley galer gourlex pathfinder pathcrawler
  roboxtractor robotxt subjs jsfinder mx-takeover dnstake dig dirsearch feroxbuster
  wfuzz s3scanner xsschecker gosqli goop mantra shortscan

  # ensure common helpers are checked too
  sh bash python3 python pip3 go git curl wget unzip jq node npm cargo rust
  chromium chromium-browser google-chrome firefox geckodriver chromedriver
)

printf "%-25s %s\n" "TOOL" "FOUND?"
echo "-----------------------------------------------------------"

missing_count=0
for t in "${TOOLS[@]}"; do
  if command -v "$t" >/dev/null 2>&1; then
    printf "%-25s %s\n" "$t" "$(command -v "$t")"
  else
    printf "%-25s %s\n" "$t" "MISSING"
    missing_count=$((missing_count+1))
  fi
done

echo
echo "Checked ${#TOOLS[@]} tools. Missing: ${missing_count}."
if [ "${missing_count}" -gt 0 ]; then
  # write a file with only missing names
  printf "" > missing_recon_tools.txt
  for t in "${TOOLS[@]}"; do
    if ! command -v "$t" >/dev/null 2>&1; then
      printf "%s\n" "$t" >> missing_recon_tools.txt
    fi
  done
  echo "Missing tool list written to missing_recon_tools.txt"
fi

exit 0
