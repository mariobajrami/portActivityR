# All observations below are fictional; no download or account needed.
library(portActivityR)
db <- pw_open(pw_demo())

# 1. A robust trailing reference band, using only previous calendar days.
flags <- pw_anomalies(db, "Demo Bay", "2024-02-01", "2024-03-31",
                      window=14)
head(flags[,c("date","actual","baseline_median","lower","upper","status")])
subset(flags,!is.na(anomaly) & anomaly)

# 2. Keep the date of an absent observation, rather than replacing it by zero.
strict <- pw_anomalies(db,"Demo Harbour","2024-02-09","2024-02-20",window=7)
strict[,c("date","reported","baseline_coverage","status")]

# 3. Permit two unavailable historical days explicitly, retaining coverage.
relaxed <- pw_anomalies(db,"Demo Harbour","2024-02-09","2024-02-20",
                       window=7,min_valid=5)
relaxed[,c("date","actual","baseline_coverage","status")]

# These flags describe unusual reported activity; they cannot establish
# the cause of an anomaly or certify a cancelled vessel movement.
