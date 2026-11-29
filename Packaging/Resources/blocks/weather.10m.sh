#!/bin/zsh
# City,days|hours,celsius|fahrenheit
# version: 1
# Weather data by Open-Meteo.com (CC BY 4.0). A DeckOut script block: see DeckOut's README.
export LC_ALL=C   # English day names and a dot for decimals, whatever the Mac's language
set -e            # any failed request or missing field ends the run, with nothing printed
setopt extended_glob

# Settings, as typed in the block: "Paris, US,hours,fahrenheit". The four words can come in any
# order and case; whatever is left, put back together with commas, is the city.
mode=days unit=celsius parts=()
for word in "${(@s:,:)1}"; do
  case ${(L)${${word##[[:space:]]#}%%[[:space:]]#}} in
    days|hours)         mode=${(L)${word//[[:space:]]/}} ;;
    celsius|fahrenheit) unit=${(L)${word//[[:space:]]/}} ;;
    *)                  parts+=("$word") ;;
  esac
done
city=${${${(j:,:)parts}##[[:space:]]#}%%[[:space:]]#}
[[ -n $city ]] || { print -u2 "weather: no city in the settings"; exit 1 }

# Read one field of the last answer (the "json" variable) with macOS's own plutil.
field() { print -r -- "$json" | plutil -extract "$1" raw -o - - }

# Ask for the city. Its id is the GeoNames number that BBC Weather uses in its links.
json=$(curl -sf -m 10 --get --data-urlencode "name=$city" -d count=1 https://geocoding-api.open-meteo.com/v1/search)
id=$(field results.0.id) lat=$(field results.0.latitude) lon=$(field results.0.longitude)
url="https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lon&timezone=auto"
[[ $unit == fahrenheit ]] && url+="&temperature_unit=fahrenheit"

# One line per column: the figure, the weather symbol above it, the label below it.
# The first line also carries the link a tap opens.
out=
column() {  # temperature, weather code, is_day (1 or 0), label
  local figure=$(printf %.0f $1) symbol
  case $2 in
    0) symbol=☀️ ;;  1) symbol=🌤️ ;;  2) symbol=⛅ ;;  3) symbol=☁️ ;;  45|48) symbol=🌫️ ;;
    5[1-7]) symbol=🌦️ ;;
    6[1-7]|8[0-2]) symbol=🌧️ ;;  7[1-7]|85|86) symbol=🌨️ ;;  9[5-9]) symbol=⛈️ ;;  *) symbol=☁️ ;;
  esac
  [[ $3 == 0 && $2 == [01] ]] && symbol=🌙
  [[ -z $out ]] && href=" href=https://www.bbc.co.uk/weather/$id" || href=
  out+="${figure/#-0/0}° | top=$symbol label=$4$href"$'\n'
}

if [[ $mode == days ]]; then
  json=$(curl -sf -m 10 "$url&daily=temperature_2m_max,weather_code&forecast_days=3")
  for n in 0 1 2; do
    day=$(date -j -f %Y-%m-%d "$(field daily.time.$n)" +%a)
    column $(field daily.temperature_2m_max.$n) $(field daily.weather_code.$n) 1 ${(U)day}
  done
else
  json=$(curl -sf -m 10 "$url&current=temperature_2m,weather_code,is_day&hourly=temperature_2m,weather_code,is_day&forecast_hours=3")
  column $(field current.temperature_2m) $(field current.weather_code) $(field current.is_day) NOW
  for n in 1 2; do
    time=$(field hourly.time.$n)
    column $(field hourly.temperature_2m.$n) $(field hourly.weather_code.$n) $(field hourly.is_day.$n) ${time#*T}
  done
fi
print -rn -- "$out"
