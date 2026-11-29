#!/bin/zsh
# City,days|hours,celsius|fahrenheit
# version: 1
# Weather data by Open-Meteo.com (CC BY 4.0). A DeckOut script block: see DeckOut's README.
export LC_ALL=C   # English day names and a dot for decimals, whatever the Mac's language
set -e            # a failed request or a missing value ends the run, with nothing printed

fail() { print -u2 "weather: $1"; exit 1 }

# The settings arrive as $1, like "Paris, US,hours,fahrenheit". Split them at the commas. The words
# days, hours, celsius and fahrenheit (any case, any order) pick the span and the units; whatever is
# left is the city.
mode=days unit=celsius city=
for word in "${(@s:,:)1}"; do
  [[ $word =~ '^ *(.*[^ ]) *$' ]] || continue   # nothing between two commas
  word=$match[1]                                # the word without the spaces around it
  case ${(L)word} in
    days|hours)         mode=${(L)word} ;;
    celsius|fahrenheit) unit=${(L)word} ;;
    *)                  city+=", $word" ;;
  esac
done
city=${city#, }
[[ -n $city ]] || fail "no city in the settings"

# Read one value from the last answer (the "json" variable) with macOS's own plutil.
field() { print -r -- "$json" | plutil -extract "$1" raw -o - - }
# The same, but it must be a number: nothing else may reach the web address or the block.
number() {
  local value=$(field $1)
  [[ $value == (|-)<->(|.<->) ]] || fail "$1 is not a number"
  print -r -- $value
}

# Ask for the city. Its id is the GeoNames number that BBC Weather uses in its links.
json=$(curl -sf -m 10 --get --data-urlencode "name=$city" -d count=1 https://geocoding-api.open-meteo.com/v1/search)
id=$(field results.0.id)
lat=$(number results.0.latitude)
lon=$(number results.0.longitude)
[[ $id == <-> ]] || fail "no place id"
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
    date=$(field daily.time.$n)
    temp=$(number daily.temperature_2m_max.$n)
    code=$(number daily.weather_code.$n)
    day=$(date -j -f %Y-%m-%d $date +%a)
    column $temp $code 1 ${(U)day}
  done
else
  json=$(curl -sf -m 10 "$url&current=temperature_2m,weather_code,is_day&hourly=temperature_2m,weather_code,is_day&forecast_hours=3")
  temp=$(number current.temperature_2m)
  code=$(number current.weather_code)
  day=$(number current.is_day)
  column $temp $code $day NOW
  for n in 1 2; do
    time=$(field hourly.time.$n)
    temp=$(number hourly.temperature_2m.$n)
    code=$(number hourly.weather_code.$n)
    day=$(number hourly.is_day.$n)
    [[ $time == *T[0-9][0-9]:[0-9][0-9] ]] || fail "odd time $time"
    column $temp $code $day ${time#*T}
  done
fi
print -rn -- "$out"
