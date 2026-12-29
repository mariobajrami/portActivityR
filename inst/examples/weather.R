# Weather integration: all inputs here are fictional.
library(portActivityR)
db <- pw_open(pw_demo())
ports <- pw_panel(db, c("Demo Bay","Demo Harbour"),
                  "2024-02-10","2024-02-12",metrics="portcalls")
weather <- data.frame(weather_id=rep("Demo weather station",2),
                      date=c("2024-02-10","2024-02-12"),
                      wind_ms=c(0,15),wave_m=c(0.7,2.1))
mapping <- data.frame(portid=c("port90001","port90002"),
                      weather_id="Demo weather station")
joined <- pw_weather(ports,weather,c("wind_ms","wave_m"),
                     c(wind_ms="m/s",wave_m="m"),
                     "Fictional daily maxima",weather_tz="UTC",port_tz="UTC",
                     mapping=mapping)
print(joined)
# A threshold is illustrative only; missing weather remains NA.
joined$high_wind <- joined$wx_wind_ms >= 12
print(table(joined$high_wind,useNA="always"))
print(attr(joined,"pw_weather_provenance"))
# For already-downloaded weather CSVs, use a path instead of 'weather'.
# Explicitly document time zone and unit conventions. Never silently join
# weather daily maxima on local time to activity defined on UTC intervals.
