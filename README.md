# Skiwidget

**TL;DR** See local temperature, wind and avalanche danger on your Omarchy bar. Click for seven days of Yr weather, then pick a day to read Varsom’s bulletin and see which slopes and elevations are affected. A gray **?** means no verified rating is available.

## Quick install

You need Omarchy with the Quickshell bar, Git, Python 3.11+ and GNU `timeout`. No API key required.

1. Download and install the widget.

   ```sh
   git clone https://github.com/jvierine/skiwidget.git
   cd skiwidget
   omarchy plugin validate "$PWD/jvierine.skiwidget"
   mkdir -p ~/.config/omarchy/plugins
   cp -R jvierine.skiwidget ~/.config/omarchy/plugins/
   ```

2. In `~/.config/omarchy/shell.json`, change `"id": "omarchy.weather"` to `"id": "jvierine.skiwidget"`. If you don’t have a weather entry, run `omarchy bar put jvierine.skiwidget --section centerEnd` instead.
3. Run `omarchy restart shell`. Click the new badge to open the forecast.

## Choose a location

The default is Tromsø. To switch to Lyngseidet, run

```sh
omarchy bar set jvierine.skiwidget location '{"name":"Lyngseidet","lat":69.5760,"lon":20.2180}' --json
```

Replace the name and decimal coordinates together. The name is a display label. The coordinates determine both the Yr forecast point and the Varsom region. The popup shows both names. Outside Varsom coverage, weather can still appear with a gray **?**. All days use Norwegian time.

## Tromsø new snow

Choose **New snow** (Nysnø) and step through the past week with the date arrows. Switching to **Snow depth** keeps the selected date. The [seNorge fresh snow layer](https://senorge.no/images/legend/grid/sdfsw.cll.no.svg) shows modelled centimetres of new snow over the 24 hours ending at 07:00 the following morning in Norwegian standard time. Today includes forecast snowfall. Possible snow has its own colour. Snow quality and avalanche danger cannot be inferred from this layer. Both maps share the terrain cache and request their own dated overlays on demand.

## Tromsø snow depth

<img src="docs/snow-depth.png" width="512" alt="Tromsø snow depth with the date selector and centimetre scale">

Choose **Snow depth** (Snødybde) below the weather table. The arrows step through today and the six preceding dates in Oslo time. **Today** jumps back. Hold the map to see the underlying terrain. Click **Avalanche** or a forecast row to return to the bulletin. The arrows in that view browse forecast dates independently.

The map always covers a 102 × 68 km area around Tromsø, even if the forecast location changes. The colours show modelled total snow depth in centimetres, not fresh snowfall or avalanche danger. The uncoloured background has no depth value. See [seNorge](https://senorge.no/) and its [snow-depth legend](https://senorge.no/images/legend/grid/sd.cll.no.svg).

Opening this view requests the selected date from NVE and a fixed grayscale basemap from © [Kartverket](https://wms.geonorge.no/skwms1/wms.topograatone?service=WMS&request=GetCapabilities). No device coordinates are sent for these layers. The widget caches the terrain for 30 days and depth for one hour for today and yesterday, one day for older dates. Refresh requests a new depth layer. There is no background map polling.

## Does it work on other Hyprland setups?

The popup needs Omarchy’s Quickshell bar, theme and controls. Hyprland alone, stock Quickshell and Waybar cannot load this plugin directly. The Python reader works independently and prints JSON. From the checkout, run

```sh
python3 jvierine.skiwidget/forecast.py en --location '{"name":"Lyngseidet","lat":69.5760,"lon":20.2180}'
```

## Preview

<img src="docs/skiwidget.png" width="538" alt="Skiwidget on the Omarchy bar with the Tromsø forecast, avalanche danger ratings, windward and lee sides, slope compass and elevation diagram">

## Options

Right-click to refresh. The wind arrow points **toward** the direction the air is moving. Compass labels show where it comes **from**.

To hide the temperature or wind, or turn off automatic updates, set the corresponding option to `false` in the widget’s bar entry.

```json
{"id":"jvierine.skiwidget","showTemperature":true,"showWind":true,"autoRefresh":true}
```

To keep the weather shortcut, add this to `~/.config/hypr/bindings.lua`.

```lua
o.rebind("SUPER + CTRL + ALT + W", "Toggle ski weather", "omarchy-shell shell toggle jvierine.skiwidget")
```

## Reading the forecast

- Green **1** low, yellow **2** moderate, orange **3** considerable, red **4** high, black with red border **5** very high. A gray **?** means no verified rating. An outlook is preliminary. The widget never extrapolates ratings.
- The table summarizes forecast samples for the selected point in Norwegian local time. Today's row covers the remaining hours. The icon is the sample nearest noon. Low, high and maximum sustained wind are sampled values, with coarser intervals later in the week. Compass labels indicate where the wind comes **from**.
- The ridge sketch uses Varsom's mountain wind, including a second direction when a shift is given. It illustrates approximate windward and lee sides. Local wind, terrain and older snow deposits can differ. Use the highlighted compass sectors and elevation bands for each published avalanche problem. The mountain profile is schematic and the numerical elevations are metres above sea level.
- Forecasts apply to a region. Always read the full [Varsom forecast](https://www.varsom.no/snoskred/varsling/) and check [Regobs observations](https://regobs.no/) before a trip. An unmarked slope can still be dangerous.
- English and Norwegian interface. The full assessment can be Norwegian even when the summary is English.

## Data and privacy

Weather from [MET Norway / Yr](https://api.met.no/weatherapi/locationforecast/2.0/documentation), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), aggregated locally. Regional bulletins from [NVE / Varsom](https://api.nve.no/doc/snoeskredvarsel/). The widget sends your configured coordinates to both providers, rounded to four decimal places. It does not detect your device location or require an API key.

Automatic refresh contacts both providers on startup and about every 15 minutes, with an hourly and Norwegian midnight check. Responses are cached under the user's cache directory. Set `autoRefresh` to false for manual refresh only. The widget hides expired ratings at the date change or after an hour without an update.

Run offline tests with `python3 -B -m unittest`.
