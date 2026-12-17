# Reference Docs (PLI/RPLI Rate Tables Status)

Official India Post PLI/RPLI premium tables are stored in `assets/data/rates.json`.
As of v1.4.1:
- **RPLI Gram Santosh (Table IX)**: Monthly, Quarterly, Half-Yearly, and Yearly tables are populated.
- **RPLI Gram Suraksha (Table VII)**: Monthly, Quarterly, Half-Yearly, and Yearly tables are populated.
- **RPLI Gram Sumangal (Table X)** & **RPLI Gram Priya (Table XI)**: All four payment modes are populated.
- **PLI Santosh (Table II)**: All four payment modes are populated.
- **PLI Suraksha (Table I)**, **PLI Sumangal (Table IV)**, and **PLI Yugal Suraksha (Table V)**: India Post PDFs publish official Monthly tables; Quarterly, Half-Yearly, and Yearly modes are automatically computed via India Post's standard modal rebate safeguard (`Q = M×3`, `HY = M×6×0.99`, `Y = M×12×0.98`, rounded to the nearest rupee).
