# Skiwidget

A Tromsø weather and avalanche widget for the Omarchy desktop. The bar shows the Yr forecast for the current hour, wind blowing **toward** the arrow, and the regional Varsom danger level. Click to see seven days starting today. Select a row for the bulletin, terrain diagrams and source links. Scroll longer assessments. Right-click to refresh.

## Install

Requires Omarchy with the Quickshell bar, Python 3.10+ with system time zones, and GNU timeout. From the checkout, run

```sh
omarchy plugin validate "$PWD/jvierine.skiwidget"
mkdir -p ~/.config/omarchy/plugins
cp -R jvierine.skiwidget ~/.config/omarchy/plugins/
```

Replace the existing weather entry in the bar layout in `~/.config/omarchy/shell.json` with

```json
{"id":"jvierine.skiwidget","showTemperature":true,"showWind":true,"autoRefresh":true}
```

Run `omarchy restart shell` after installing or upgrading to clear cached QML. To keep the existing weather shortcut, add this to the user's Hyprland bindings after Omarchy loads.

```lua
o.rebind("SUPER + CTRL + ALT + W", "Toggle ski weather", "omarchy-shell shell toggle jvierine.skiwidget")
```

## Reading the forecast

- Green **1** low, yellow **2** moderate, orange **3** considerable, red **4** high, black with red border **5** very high. A gray **?** means no verified rating. An outlook is preliminary. The widget never extrapolates ratings.
- The table summarizes available Tromsø city forecast samples in Norwegian local time. Today's row covers the remaining hours. The icon is the sample nearest noon. Low, high and maximum sustained wind are sampled values, with coarser intervals later in the week. Compass labels indicate where the wind comes **from**.
- The ridge sketch uses Varsom's mountain wind, including a second direction when a shift is given. It illustrates approximate windward and lee sides. Local wind, terrain and older snow deposits can differ. Use the highlighted compass sectors and elevation bands for each published avalanche problem. The mountain profile is schematic and the numerical elevations are metres above sea level.
- Forecasts apply to a region. Always read the full [Varsom forecast](https://www.varsom.no/snoskred/varsling/varsel/Troms%C3%B8/) and check [Regobs observations](https://regobs.no/) before a trip. An unmarked slope can still be dangerous.
- English and Norwegian interface. The full assessment can be Norwegian even when the summary is English.

## Data and privacy

Weather from [MET Norway / Yr](https://api.met.no/weatherapi/locationforecast/2.0/documentation), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), aggregated locally. Regional bulletins from [NVE / Varsom](https://api.nve.no/doc/snoeskredvarsel/), region 3011. No API keys. The fixed forecast point is Tromsø city centre. No device geolocation.

Automatic refresh contacts both providers on startup and about every 15 minutes, with an hourly and Norwegian midnight check. Responses are cached under the user's cache directory. Set `autoRefresh` to false for manual refresh only. The widget hides expired ratings at the date change or after an hour without an update.

Run offline tests with `python3 -B -m unittest`.
