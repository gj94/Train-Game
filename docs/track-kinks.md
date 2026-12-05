# Sharp turns in the laid track (survey of 6 December 2026)

The user, driving V016 in R107: "very sharp turns in the tracks" between Walayar and Ettimadai and
at a place before it, seen on the dispatcher's map at its 20 m scale (`.local/cosmetic/sharp-turn-0025.png`
on the main PC). The track's shape is the simulation's own (`sim/layouts`, `data/routes/kerala_coast/lines`),
so mending it changes the railway and needs the day re-made: for the PC that owns the layout.

`tools/survey_track_kinks.gd` (headless; `-- --degrees=3 --radius=180`) lists every place where the
direction changes by more than that at one point of an edge, or where an edge runs on into the next
(the straightest continuation at a node). Running lines and platform roads only below; turnout and depot
roads are counted apart. Positions are map metres (x east, z south). A "joint" at a platform end with a
crossover (`KZK_P4 -> KZK_XRU0`, 83 degrees) may be the survey pairing a road with a crossover that
leaves it backwards: check those by eye before believing them.

```
KINKS 96 on running lines and platform roads, 54 on turnout and depot roads (over 3.0 degrees at a point, radius under 180 m)
  SRRB_SRRA        20
  KZK              9
  TVC              6
  WRA_ETMD         5
  ETMD_MDKI        4
  MDKI             4
  GUV_LLEAD        4
  GUV_END          4
  GUV              3
  SRR              3
  ERSC_ERSD        3
  CRY              2
  PRND_QLN         2
  MYY              2
  PGT_KJKD         2
  MQU              2
  MNY              2
  VRLR_NJT         2
  CYN_MVLK         2
  TRVL_CNGR        2
  DAVM             2
  TVCN             2
  KJKD_WRA         2
  MVLK_KYJ         1
  VNB_NIL          1
  PNQ_AMLR         1
  AMLR_GUV         1
  KFQ_KTYM         1
  CKI_DINR         1
  KPTM             1
KINK  83.3 deg  joint  KZK_P4 -> KZK_XRU0                           at (64158, 156162)
KINK  83.3 deg  joint  KZK_P2 -> KZK_XRU0                           at (64158, 156162)
KINK  65.0 deg  point  KJKD_WRA_D0                                  at (50561, -92570)  radius 3 m
KINK  64.2 deg  joint  KJKD_WRA_D0 -> KJKD_WRA_D1_C0                at (50561, -92574)
KINK  55.4 deg  point  WRA_ETMD_D8                                  at (63348, -102276)  radius 2 m
KINK  54.2 deg  joint  WRA_ETMD_D7 -> WRA_ETMD_D8                   at (63347, -102276)
KINK  21.0 deg  joint  WRA_ETMD_U4 -> WRA_ETMD_U5                   at (62515, -101498)
KINK  20.7 deg  point  ETMD_MDKI_D4                                 at (68159, -103507)  radius 7 m
KINK  20.7 deg  joint  ETMD_MDKI_D3 -> ETMD_MDKI_D4                 at (68157, -103507)
KINK  20.2 deg  joint  ERSC_ERSD_U_M0 -> ERS_C2LEAD                 at (-724, -1614)
KINK  18.4 deg  joint  KPTM_PVRD_D1 -> KPTM_PVRD_D2                 at (14846, 12776)
KINK  16.4 deg  point  SRRB_SRRA_D0                                 at (-1533, -87615)  radius 5 m
KINK  16.3 deg  joint  TVCN_XRD0 -> TVCN_XRD1                       at (67283, 161456)
KINK  16.3 deg  point  TVCN_XRD1                                    at (67283, 161456)  radius 4 m
KINK  13.1 deg  joint  SRR_PLEAD -> SRR_SRRA_M0_C0                  at (-2309, -87525)
KINK  10.6 deg  point  SRRB_SRRA_U0                                 at (-1516, -87614)  radius 13 m
KINK  10.4 deg  point  SRRB_SRRA_D0                                 at (-1517, -87621)  radius 20 m
KINK  10.3 deg  point  SRRB_SRRA_U0                                 at (-1530, -87608)  radius 14 m
KINK   9.6 deg  point  GUV_END_D                                    at (-28061, -70326)  radius 8 m
KINK   9.5 deg  point  GUV_END_U                                    at (-28050, -70333)  radius 8 m
KINK   9.5 deg  joint  GUV_END_U -> GUV_P2                          at (-28050, -70333)
KINK   9.5 deg  joint  GUV_END_D -> GUV_P3                          at (-28061, -70326)
KINK   9.3 deg  joint  GUV_LLEAD_U -> GUV_P2                        at (-27439, -69492)
KINK   9.2 deg  point  GUV_P2                                       at (-27439, -69492)  radius 8 m
KINK   9.1 deg  joint  DAVM_PASA_M3 -> DAVM_PASA_M4                 at (95121, 178552)
KINK   8.9 deg  joint  ETMD_MDKI_D0 -> ETMD_MDKI_D1_C0              at (65824, -103453)
KINK   8.9 deg  point  DAVM_PASA_M4                                 at (95121, 178552)  radius 8 m
KINK   8.6 deg  point  SRRB_SRRA_U0                                 at (-1519, -87614)  radius 16 m
KINK   8.4 deg  point  SRRB_SRRA_D0                                 at (-1521, -87620)  radius 24 m
KINK   7.8 deg  joint  KZK_P4 -> KZK_XLU0                           at (64044, 155129)
KINK   7.8 deg  point  KZK_XLU0                                     at (64044, 155129)  radius 9 m
KINK   7.7 deg  joint  KZK_P2 -> KZK_XLU0                           at (64044, 155129)
KINK   7.7 deg  point  ETMD_MDKI_D0                                 at (65822, -103454)  radius 18 m
KINK   7.3 deg  point  CKI_DINR_U0                                  at (3317, -36674)  radius 10 m
KINK   7.3 deg  point  SRRB_SRRA_U0                                 at (-1532, -87608)  radius 20 m
KINK   7.2 deg  joint  TRVL_CNGR_U3 -> TRVL_CNGR_U4                 at (33698, 67220)
KINK   7.0 deg  point  TRVL_CNGR_U3                                 at (33698, 67220)  radius 10 m
KINK   6.8 deg  point  KZK_P1                                       at (64166, 156161)  radius 11 m
KINK   6.8 deg  joint  KZK_P1 -> KZK_XRD0                           at (64166, 156161)
KINK   6.8 deg  joint  KZK_P3 -> KZK_XRD0                           at (64166, 156161)
KINK   6.7 deg  joint  KFQ_KTYM_U1_C1 -> KFQ_KTYM_U2                at (25220, 40084)
KINK   6.7 deg  point  KZK_P3                                       at (64166, 156161)  radius 11 m
KINK   6.6 deg  joint  VRLR_NJT_U3 -> VRLR_NJT_U4                   at (123130, 195416)
KINK   6.3 deg  point  VRLR_NJT_U3                                  at (123130, 195416)  radius 12 m
KINK   6.0 deg  point  MNY_PLL_U1                                   at (23094, -90090)  radius 12 m
KINK   6.0 deg  joint  MNY_PLL_U0 -> MNY_PLL_U1                     at (23094, -90090)
KINK   5.9 deg  point  SRRB_SRRA_D0                                 at (-1514, -87621)  radius 30 m
KINK   5.3 deg  point  SRRB_SRRA_U0                                 at (-1514, -87615)  radius 27 m
KINK   5.3 deg  joint  AMLR_GUV_M14 -> GUV_LLEAD_D                  at (-27332, -69323)
KINK   5.2 deg  point  GUV_LLEAD_D                                  at (-27332, -69323)  radius 14 m
KINK   5.1 deg  point  GUV_LLEAD_U                                  at (-27332, -69323)  radius 14 m
KINK   5.1 deg  point  SRRB_SRRA_U0                                 at (-1521, -87613)  radius 28 m
KINK   5.1 deg  point  TVC_XLD0                                     at (72151, 163177)  radius 15 m
KINK   5.0 deg  point  SRRB_SRRA_D0                                 at (-1524, -87619)  radius 35 m
KINK   4.9 deg  joint  TVC_P2 -> TVC_XLU0                           at (72175, 163187)
KINK   4.9 deg  joint  TVC_XLD0 -> TVC_XLD1                         at (72151, 163177)
KINK   4.8 deg  joint  PGT_KJKD_U8 -> PGT_KJKD_U9                   at (46219, -92808)
KINK   4.7 deg  point  PGT_KJKD_U8                                  at (46218, -92808)  radius 15 m
KINK   4.7 deg  joint  MYY_PVU_U0 -> MYY_PVU_U1                     at (39908, 125731)
KINK   4.7 deg  point  TVC_P2                                       at (72175, 163187)  radius 16 m
KINK   4.6 deg  point  MYY_PVU_U0                                   at (39908, 125731)  radius 16 m
KINK   4.5 deg  joint  MDKI_PTJ_U0 -> MDKI_PTJ_U1                   at (71884, -104218)
KINK   4.4 deg  point  CRY_PGZ_U3                                   at (56199, 146451)  radius 17 m
KINK   4.4 deg  joint  CRY_PGZ_U2_C1 -> CRY_PGZ_U3                  at (56199, 146451)
KINK   4.3 deg  point  MDKI_PTJ_U1                                  at (71884, -104218)  radius 17 m
KINK   4.1 deg  point  SRRB_SRRA_D0                                 at (-1531, -87616)  radius 29 m
KINK   4.0 deg  point  SRRB_SRRA_D0                                 at (-1732, -87535)  radius 37 m
KINK   3.9 deg  point  GUV_P3                                       at (-27450, -69484)  radius 18 m
KINK   3.9 deg  point  GUV_P1                                       at (-27450, -69484)  radius 19 m
KINK   3.8 deg  joint  TVC_P1 -> TVC_XLD0                           at (72176, 163183)
KINK   3.8 deg  joint  GUV_LLEAD_D -> GUV_P1                        at (-27450, -69484)
KINK   3.7 deg  point  TVC_P1                                       at (72176, 163183)  radius 20 m
KINK   3.7 deg  point  PRND_QLN_D2                                  at (36576, 114802)  radius 20 m
KINK   3.6 deg  point  MQU_XRU1                                     at (59860, 149784)  radius 21 m
KINK   3.6 deg  joint  MVLK_KYJ_U3 -> MVLK_KYJ_U4                   at (25590, 83863)
KINK   3.6 deg  point  SRR_PLEAD                                    at (-2313, -87526)  radius 41 m
KINK   3.5 deg  point  CYN_MVLK_U3_C1                               at (29250, 78433)  radius 21 m
KINK   3.5 deg  joint  MQU_XRU0 -> MQU_XRU1                         at (59860, 149784)
KINK   3.5 deg  point  SRRB_SRRA_D0                                 at (-1509, -87620)  radius 38 m
KINK   3.4 deg  joint  PRND_QLN_D1 -> PRND_QLN_D2                   at (36576, 114802)
KINK   3.3 deg  point  SRRB_SRRA_U0                                 at (-1535, -87608)  radius 43 m
KINK   3.3 deg  point  VNB_NIL_M6                                   at (-5033, -142394)  radius 22 m
KINK   3.3 deg  point  SRRB_SRRA_U0                                 at (-1528, -87609)  radius 44 m
KINK   3.3 deg  point  SRR_PLEAD                                    at (-2347, -87526)  radius 44 m
KINK   3.3 deg  point  SRRB_SRRA_D0                                 at (-1571, -87609)  radius 45 m
KINK   3.2 deg  point  MDKI_PTJ_D4                                  at (72746, -106638)  radius 23 m
KINK   3.2 deg  joint  MDKI_PTJ_D3 -> MDKI_PTJ_D4                   at (72746, -106638)
KINK   3.2 deg  joint  CYN_MVLK_U3_C1 -> CYN_MVLK_U4                at (29250, 78433)
KINK   3.2 deg  point  SRRB_SRRA_U0                                 at (-1509, -87614)  radius 46 m
KINK   3.1 deg  point  ERSC_ERSD_U_M0                               at (-696, -1572)  radius 46 m
KINK   3.1 deg  point  WRA_ETMD_U3                                  at (61801, -100842)  radius 24 m
KINK   3.1 deg  point  SRRB_SRRA_D0                                 at (-1973, -87187)  radius 47 m
KINK   3.1 deg  point  PNQ_AMLR_M0_C0                               at (-9774, -63596)  radius 46 m
KINK   3.1 deg  joint  ERSC_ERSD_D_M0 -> ERS_C1LEAD                 at (-774, -1807)
KINK   3.0 deg  joint  WRA_ETMD_U3 -> WRA_ETMD_U4                   at (61801, -100842)
KINK   3.0 deg  point  SRRB_SRRA_D0                                 at (-1536, -87615)  radius 51 m
```
