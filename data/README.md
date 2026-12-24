# Data

Download the FY2010–FY2019 7(a) file from the [SBA 7(a) & 504 FOIA page](https://data.sba.gov/dataset/7a-504-foia) and save it here as:

```
data/FOIA_7a_FY2010_FY2019_asof_260930.csv
```

SBA replaces the file every quarter. If yours has a later date in its name, update `raw_file` in `R/01_clean_data.R`. Later versions include newer loan outcomes, so results will differ a little.
