| # | script | property | precondition | precondition source | result | expected | time (s) |
|---|---|---|---|---|---|---|---|
| 1 | mc_pair | 1a shard_pair L167: a == min(trailing ones(n), 8) | all n | - | PROVED | PROVED | 0.02 |
| 2 | mc_pair | 1a' same with ARU_SHARD_CTZ=1 (31 - clz(x & -x)) | all n | - | PROVED | PROVED | 0.03 |
| 3 | mc_pair | 1c shard_pair L187-191: n >> b, b == min(tz(n), 31), low b bits zero (b even T-steps) | all 128-bit states | - | PROVED | PROVED | 1.07 |
| 4 | mc_pair | 1c' L187 with ARU_SHARD_CTZ=1 | all | - | PROVED | PROVED | 0.05 |
| 5 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=0 | all words | - | PROVED | PROVED | 0.0 |
| 6 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=1 | all words | - | PROVED | PROVED | 0.0 |
| 7 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=2 | all words | - | PROVED | PROVED | 0.0 |
| 8 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=3 | all words | - | PROVED | PROVED | 0.0 |
| 9 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=4 | all words | - | PROVED | PROVED | 0.0 |
| 10 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=5 | all words | - | PROVED | PROVED | 0.0 |
| 11 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=6 | all words | - | PROVED | PROVED | 0.0 |
| 12 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=7 | all words | - | PROVED | PROVED | 0.0 |
| 13 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=8 | all words | - | PROVED | PROVED | 0.0 |
| 14 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=9 | all words | - | PROVED | PROVED | 0.0 |
| 15 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=10 | all words | - | PROVED | PROVED | 0.0 |
| 16 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=11 | all words | - | PROVED | PROVED | 0.0 |
| 17 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=12 | all words | - | PROVED | PROVED | 0.0 |
| 18 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=13 | all words | - | PROVED | PROVED | 0.0 |
| 19 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=14 | all words | - | PROVED | PROVED | 0.0 |
| 20 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=15 | all words | - | PROVED | PROVED | 0.0 |
| 21 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=16 | all words | - | PROVED | PROVED | 0.0 |
| 22 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=17 | all words | - | PROVED | PROVED | 0.0 |
| 23 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=18 | all words | - | PROVED | PROVED | 0.0 |
| 24 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=19 | all words | - | PROVED | PROVED | 0.0 |
| 25 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=20 | all words | - | PROVED | PROVED | 0.0 |
| 26 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=21 | all words | - | PROVED | PROVED | 0.0 |
| 27 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=22 | all words | - | PROVED | PROVED | 0.0 |
| 28 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=23 | all words | - | PROVED | PROVED | 0.0 |
| 29 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=24 | all words | - | PROVED | PROVED | 0.0 |
| 30 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=25 | all words | - | PROVED | PROVED | 0.0 |
| 31 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=26 | all words | - | PROVED | PROVED | 0.0 |
| 32 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=27 | all words | - | PROVED | PROVED | 0.0 |
| 33 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=28 | all words | - | PROVED | PROVED | 0.0 |
| 34 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=29 | all words | - | PROVED | PROVED | 0.0 |
| 35 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=30 | all words | - | PROVED | PROVED | 0.0 |
| 36 | mc_pair | 1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s=31 | all words | - | PROVED | PROVED | 0.0 |
| 37 | mc_pair | 1b shard_pair<false> odd run C=97 a=0 | n + 1 <= 3^8 2^(C-18), a=0 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.2 |
| 38 | mc_pair | 1b shard_pair<false> odd run C=97 a=1 | n + 1 <= 3^8 2^(C-18), a=1 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.26 |
| 39 | mc_pair | 1b shard_pair<false> odd run C=97 a=2 | n + 1 <= 3^8 2^(C-18), a=2 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.51 |
| 40 | mc_pair | 1b shard_pair<false> odd run C=97 a=3 | n + 1 <= 3^8 2^(C-18), a=3 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.53 |
| 41 | mc_pair | 1b shard_pair<false> odd run C=97 a=4 | n + 1 <= 3^8 2^(C-18), a=4 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.31 |
| 42 | mc_pair | 1b shard_pair<false> odd run C=97 a=5 | n + 1 <= 3^8 2^(C-18), a=5 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.72 |
| 43 | mc_pair | 1b shard_pair<false> odd run C=97 a=6 | n + 1 <= 3^8 2^(C-18), a=6 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.28 |
| 44 | mc_pair | 1b shard_pair<false> odd run C=97 a=7 | n + 1 <= 3^8 2^(C-18), a=7 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.39 |
| 45 | mc_pair | 1b shard_pair<false> odd run C=97 a=8 | n + 1 <= 3^8 2^(C-18), a=8 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.3 |
| 46 | mc_pair | 1b shard_pair<true> odd run C=97 a=0 | n + 1 <= floor(2^136/3^8), a=0 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 0.31 |
| 47 | mc_pair | 1b shard_pair<true> odd run C=97 a=1 | n + 1 <= floor(2^136/3^8), a=1 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 0.78 |
| 48 | mc_pair | 1b shard_pair<true> odd run C=97 a=2 | n + 1 <= floor(2^136/3^8), a=2 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 1.63 |
| 49 | mc_pair | 1b shard_pair<true> odd run C=97 a=3 | n + 1 <= floor(2^136/3^8), a=3 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 2.18 |
| 50 | mc_pair | 1b shard_pair<true> odd run C=97 a=4 | n + 1 <= floor(2^136/3^8), a=4 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 1.17 |
| 51 | mc_pair | 1b shard_pair<true> odd run C=97 a=5 | n + 1 <= floor(2^136/3^8), a=5 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 0.68 |
| 52 | mc_pair | 1b shard_pair<true> odd run C=97 a=6 | n + 1 <= floor(2^136/3^8), a=6 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 7.32 |
| 53 | mc_pair | 1b shard_pair<true> odd run C=97 a=7 | n + 1 <= floor(2^136/3^8), a=7 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 2.77 |
| 54 | mc_pair | 1b shard_pair<true> odd run C=97 a=8 | n + 1 <= floor(2^136/3^8), a=8 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 2.13 |
| 55 | mc_pair | 1b shard_pair<false> odd run C=100 a=0 | n + 1 <= 3^8 2^(C-18), a=0 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.37 |
| 56 | mc_pair | 1b shard_pair<false> odd run C=100 a=1 | n + 1 <= 3^8 2^(C-18), a=1 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.17 |
| 57 | mc_pair | 1b shard_pair<false> odd run C=100 a=2 | n + 1 <= 3^8 2^(C-18), a=2 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.37 |
| 58 | mc_pair | 1b shard_pair<false> odd run C=100 a=3 | n + 1 <= 3^8 2^(C-18), a=3 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.37 |
| 59 | mc_pair | 1b shard_pair<false> odd run C=100 a=4 | n + 1 <= 3^8 2^(C-18), a=4 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.3 |
| 60 | mc_pair | 1b shard_pair<false> odd run C=100 a=5 | n + 1 <= 3^8 2^(C-18), a=5 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 1.36 |
| 61 | mc_pair | 1b shard_pair<false> odd run C=100 a=6 | n + 1 <= 3^8 2^(C-18), a=6 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.64 |
| 62 | mc_pair | 1b shard_pair<false> odd run C=100 a=7 | n + 1 <= 3^8 2^(C-18), a=7 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.96 |
| 63 | mc_pair | 1b shard_pair<false> odd run C=100 a=8 | n + 1 <= 3^8 2^(C-18), a=8 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.37 |
| 64 | mc_pair | 1b shard_pair<true> odd run C=100 a=0 | n + 1 <= floor(2^136/3^8), a=0 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 0.16 |
| 65 | mc_pair | 1b shard_pair<true> odd run C=100 a=1 | n + 1 <= floor(2^136/3^8), a=1 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 0.75 |
| 66 | mc_pair | 1b shard_pair<true> odd run C=100 a=2 | n + 1 <= floor(2^136/3^8), a=2 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 2.73 |
| 67 | mc_pair | 1b shard_pair<true> odd run C=100 a=3 | n + 1 <= floor(2^136/3^8), a=3 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 1.91 |
| 68 | mc_pair | 1b shard_pair<true> odd run C=100 a=4 | n + 1 <= floor(2^136/3^8), a=4 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 1.48 |
| 69 | mc_pair | 1b shard_pair<true> odd run C=100 a=5 | n + 1 <= floor(2^136/3^8), a=5 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 1.77 |
| 70 | mc_pair | 1b shard_pair<true> odd run C=100 a=6 | n + 1 <= floor(2^136/3^8), a=6 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 3.31 |
| 71 | mc_pair | 1b shard_pair<true> odd run C=100 a=7 | n + 1 <= floor(2^136/3^8), a=7 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 1.65 |
| 72 | mc_pair | 1b shard_pair<true> odd run C=100 a=8 | n + 1 <= floor(2^136/3^8), a=8 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 2.52 |
| 73 | mc_pair | 1b shard_pair<false> odd run C=106 a=0 | n + 1 <= 3^8 2^(C-18), a=0 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.24 |
| 74 | mc_pair | 1b shard_pair<false> odd run C=106 a=1 | n + 1 <= 3^8 2^(C-18), a=1 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.57 |
| 75 | mc_pair | 1b shard_pair<false> odd run C=106 a=2 | n + 1 <= 3^8 2^(C-18), a=2 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.64 |
| 76 | mc_pair | 1b shard_pair<false> odd run C=106 a=3 | n + 1 <= 3^8 2^(C-18), a=3 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.49 |
| 77 | mc_pair | 1b shard_pair<false> odd run C=106 a=4 | n + 1 <= 3^8 2^(C-18), a=4 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.56 |
| 78 | mc_pair | 1b shard_pair<false> odd run C=106 a=5 | n + 1 <= 3^8 2^(C-18), a=5 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.56 |
| 79 | mc_pair | 1b shard_pair<false> odd run C=106 a=6 | n + 1 <= 3^8 2^(C-18), a=6 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.53 |
| 80 | mc_pair | 1b shard_pair<false> odd run C=106 a=7 | n + 1 <= 3^8 2^(C-18), a=7 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.44 |
| 81 | mc_pair | 1b shard_pair<false> odd run C=106 a=8 | n + 1 <= 3^8 2^(C-18), a=8 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.28 |
| 82 | mc_pair | 1b shard_pair<true> odd run C=106 a=0 | n + 1 <= floor(2^136/3^8), a=0 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 0.25 |
| 83 | mc_pair | 1b shard_pair<true> odd run C=106 a=1 | n + 1 <= floor(2^136/3^8), a=1 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 0.76 |
| 84 | mc_pair | 1b shard_pair<true> odd run C=106 a=2 | n + 1 <= floor(2^136/3^8), a=2 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 1.25 |
| 85 | mc_pair | 1b shard_pair<true> odd run C=106 a=3 | n + 1 <= floor(2^136/3^8), a=3 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 1.24 |
| 86 | mc_pair | 1b shard_pair<true> odd run C=106 a=4 | n + 1 <= floor(2^136/3^8), a=4 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 1.64 |
| 87 | mc_pair | 1b shard_pair<true> odd run C=106 a=5 | n + 1 <= floor(2^136/3^8), a=5 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 1.61 |
| 88 | mc_pair | 1b shard_pair<true> odd run C=106 a=6 | n + 1 <= floor(2^136/3^8), a=6 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 3.26 |
| 89 | mc_pair | 1b shard_pair<true> odd run C=106 a=7 | n + 1 <= floor(2^136/3^8), a=7 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 3.17 |
| 90 | mc_pair | 1b shard_pair<true> odd run C=106 a=8 | n + 1 <= floor(2^136/3^8), a=8 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 3.19 |
| 91 | mc_pair | 1b shard_pair<false> odd run C=110 a=0 | n + 1 <= 3^8 2^(C-18), a=0 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.17 |
| 92 | mc_pair | 1b shard_pair<false> odd run C=110 a=1 | n + 1 <= 3^8 2^(C-18), a=1 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.33 |
| 93 | mc_pair | 1b shard_pair<false> odd run C=110 a=2 | n + 1 <= 3^8 2^(C-18), a=2 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.59 |
| 94 | mc_pair | 1b shard_pair<false> odd run C=110 a=3 | n + 1 <= 3^8 2^(C-18), a=3 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.51 |
| 95 | mc_pair | 1b shard_pair<false> odd run C=110 a=4 | n + 1 <= 3^8 2^(C-18), a=4 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.42 |
| 96 | mc_pair | 1b shard_pair<false> odd run C=110 a=5 | n + 1 <= 3^8 2^(C-18), a=5 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.63 |
| 97 | mc_pair | 1b shard_pair<false> odd run C=110 a=6 | n + 1 <= 3^8 2^(C-18), a=6 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.58 |
| 98 | mc_pair | 1b shard_pair<false> odd run C=110 a=7 | n + 1 <= 3^8 2^(C-18), a=7 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.57 |
| 99 | mc_pair | 1b shard_pair<false> odd run C=110 a=8 | n + 1 <= 3^8 2^(C-18), a=8 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.74 |
| 100 | mc_pair | 1b shard_pair<true> odd run C=110 a=0 | n + 1 <= floor(2^136/3^8), a=0 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 0.29 |
| 101 | mc_pair | 1b shard_pair<true> odd run C=110 a=1 | n + 1 <= floor(2^136/3^8), a=1 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 0.49 |
| 102 | mc_pair | 1b shard_pair<true> odd run C=110 a=2 | n + 1 <= floor(2^136/3^8), a=2 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 1.67 |
| 103 | mc_pair | 1b shard_pair<true> odd run C=110 a=3 | n + 1 <= floor(2^136/3^8), a=3 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 3.33 |
| 104 | mc_pair | 1b shard_pair<true> odd run C=110 a=4 | n + 1 <= floor(2^136/3^8), a=4 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 1.8 |
| 105 | mc_pair | 1b shard_pair<true> odd run C=110 a=5 | n + 1 <= floor(2^136/3^8), a=5 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 3.89 |
| 106 | mc_pair | 1b shard_pair<true> odd run C=110 a=6 | n + 1 <= floor(2^136/3^8), a=6 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 0.43 |
| 107 | mc_pair | 1b shard_pair<true> odd run C=110 a=7 | n + 1 <= floor(2^136/3^8), a=7 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 2.06 |
| 108 | mc_pair | 1b shard_pair<true> odd run C=110 a=8 | n + 1 <= floor(2^136/3^8), a=8 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 3.95 |
| 109 | mc_pair | 1b shard_pair<false> odd run C=123 a=0 | n + 1 <= 3^8 2^(C-18), a=0 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.16 |
| 110 | mc_pair | 1b shard_pair<false> odd run C=123 a=1 | n + 1 <= 3^8 2^(C-18), a=1 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.5 |
| 111 | mc_pair | 1b shard_pair<false> odd run C=123 a=2 | n + 1 <= 3^8 2^(C-18), a=2 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.44 |
| 112 | mc_pair | 1b shard_pair<false> odd run C=123 a=3 | n + 1 <= 3^8 2^(C-18), a=3 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.34 |
| 113 | mc_pair | 1b shard_pair<false> odd run C=123 a=4 | n + 1 <= 3^8 2^(C-18), a=4 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.48 |
| 114 | mc_pair | 1b shard_pair<false> odd run C=123 a=5 | n + 1 <= 3^8 2^(C-18), a=5 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.42 |
| 115 | mc_pair | 1b shard_pair<false> odd run C=123 a=6 | n + 1 <= 3^8 2^(C-18), a=6 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.61 |
| 116 | mc_pair | 1b shard_pair<false> odd run C=123 a=7 | n + 1 <= 3^8 2^(C-18), a=7 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.76 |
| 117 | mc_pair | 1b shard_pair<false> odd run C=123 a=8 | n + 1 <= 3^8 2^(C-18), a=8 | shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st | PROVED | PROVED | 0.32 |
| 118 | mc_pair | 1b shard_pair<true> odd run C=123 a=0 | n + 1 <= floor(2^136/3^8), a=0 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 0.28 |
| 119 | mc_pair | 1b shard_pair<true> odd run C=123 a=1 | n + 1 <= floor(2^136/3^8), a=1 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 1.01 |
| 120 | mc_pair | 1b shard_pair<true> odd run C=123 a=2 | n + 1 <= floor(2^136/3^8), a=2 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 1.42 |
| 121 | mc_pair | 1b shard_pair<true> odd run C=123 a=3 | n + 1 <= floor(2^136/3^8), a=3 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 1.45 |
| 122 | mc_pair | 1b shard_pair<true> odd run C=123 a=4 | n + 1 <= floor(2^136/3^8), a=4 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 1.99 |
| 123 | mc_pair | 1b shard_pair<true> odd run C=123 a=5 | n + 1 <= floor(2^136/3^8), a=5 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 0.85 |
| 124 | mc_pair | 1b shard_pair<true> odd run C=123 a=6 | n + 1 <= floor(2^136/3^8), a=6 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 1.88 |
| 125 | mc_pair | 1b shard_pair<true> odd run C=123 a=7 | n + 1 <= floor(2^136/3^8), a=7 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 0.6 |
| 126 | mc_pair | 1b shard_pair<true> odd run C=123 a=8 | n + 1 <= floor(2^136/3^8), a=8 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | PROVED | PROVED | 1.29 |
| 127 | mc_pair | 1b shard_pair<true> odd run C=124 a=8 (C=124, n+1 <= 2^124: tightness)<br>cex: lo=0xffffffff, mid=0xffffffff, hi=0x0, top=0x9fd1d00, code=0x43d00000019a0ffffffffffffff, spec=0x10000043d00000019a0ffffffffffffff | n + 1 <= 0x10000000000000000000000000000000, a=8 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.96 |
| 128 | mc_pair | 1b shard_pair<true> odd run C=123 a=8 (domain + 2^8: tightness of floor(2^136/3^8))<br>cex: lo=0xf652ccff, mid=0x7c5a0df7, hi=0xaa3cca6d, top=0x9fd1cd5, code=0x17ec, spec=0x1000000000000000000000000000017ec | n + 1 <= 0x9fd1cd5aa3cca6d7c5a0df7f652cd11, a=8 | shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4) | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.78 |
| 129 | mc_jump | 2a jump table K=8: entry decodes to (f, T^K(r)), T^K(r) <= 3^f-1 < 2^24 (all r, wshift 0/7) | r < 2^K | exhaustive | PROVED | PROVED | 0.01 |
| 130 | mc_jump | 2a jump table K=9: entry decodes to (f, T^K(r)), T^K(r) <= 3^f-1 < 2^24 (all r, wshift 0/7) | r < 2^K | exhaustive | PROVED | PROVED | 0.01 |
| 131 | mc_jump | 2a jump table K=10: entry decodes to (f, T^K(r)), T^K(r) <= 3^f-1 < 2^24 (all r, wshift 0/7) | r < 2^K | exhaustive | PROVED | PROVED | 0.02 |
| 132 | mc_jump | 2a jump table K=11: entry decodes to (f, T^K(r)), T^K(r) <= 3^f-1 < 2^24 (all r, wshift 0/7) | r < 2^K | exhaustive | PROVED | PROVED | 0.05 |
| 133 | mc_jump | 2a jump table K=12: entry decodes to (f, T^K(r)), T^K(r) <= 3^f-1 < 2^24 (all r, wshift 0/7) | r < 2^K | exhaustive | PROVED | PROVED | 0.11 |
| 134 | mc_jump | 2a jump table K=13: entry decodes to (f, T^K(r)), T^K(r) <= 3^f-1 < 2^24 (all r, wshift 0/7) | r < 2^K | exhaustive | PROVED | PROVED | 0.24 |
| 135 | mc_jump | 2a jump table K=14: entry decodes to (f, T^K(r)), T^K(r) <= 3^f-1 < 2^24 (all r, wshift 0/7) | r < 2^K | exhaustive | PROVED | PROVED | 0.5 |
| 136 | mc_jump | 2a jump table K=15: entry decodes to (f, T^K(r)), T^K(r) <= 3^f-1 < 2^24 (all r, wshift 0/7) | r < 2^K | exhaustive | PROVED | PROVED | 1.15 |
| 137 | mc_jump | 2a jump_value/jump_odd decode (d < 2^24, f < 16, any flags in bits 28-31) | d < 2^24, f < 16 | prune_tables.cuh L128, L184 | PROVED | PROVED | 0.0 |
| 138 | mc_jump | 2b affine lemma, induction step (all K): X = R + 2E => T(X) - T(R) = (R odd ? 3E : E) | R, E >= 0 integers | - | PROVED | PROVED | 0.01 |
| 139 | mc_jump | 2b affine lemma K=8: T^K(2^K q + r) = 3^f(r) q + T^K(r), same parities, every r < 2^K, q >= 0 | r < 2^K, q >= 0 unbounded integer | - | PROVED | PROVED | 1.54 |
| 140 | mc_jump | 2b affine lemma K=13: T^K(2^K q + r) = 3^f(r) q + T^K(r), same parities, every r < 2^K, q >= 0 | r < 2^K, q >= 0 unbounded integer | - | PROVED | PROVED | 76.85 |
| 141 | mc_jump | 2b affine lemma K=15: T^K(2^K q + r) = 3^f(r) q + T^K(r), same parities, every r < 2^K, q >= 0 | r < 2^K, q >= 0 unbounded integer | - | PROVED | PROVED | 359.98 |
| 142 | mc_jump | 2e narrow guard K=8: shard_below<91>(n) => top == 0, all 128-bit n<br>cex: lo=0x0, mid=0x0, hi=0x0, top=0xf8000000 | none | L379 | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.0 |
| 143 | mc_jump | 2e narrow guard K=8: shard_below<91>(n) <=> n < 2^91, for n < 2^123 | n < 2^123 | see 4: reachable n < 2^C - 1 or seed bound | PROVED | PROVED | 0.0 |
| 144 | mc_jump | 2e narrow guard K=8 C=110: shard_below<91>(n) => n < 2^91 for reachable n <= 2^C - 2 | n <= 2^110 - 2 | pair cutoff test L179-183 | PROVED | PROVED | 0.0 |
| 145 | mc_jump | 2e narrow guard K=8 C=119: shard_below<91>(n) => n < 2^91 for reachable n <= 2^C - 2 | n <= 2^119 - 2 | pair cutoff test L179-183 | PROVED | PROVED | 0.0 |
| 146 | mc_jump | 2e narrow guard K=8 C=120: shard_below<91>(n) => n < 2^91 for reachable n <= 2^C - 2 | n <= 2^120 - 2 | pair cutoff test L179-183 | PROVED | PROVED | 0.0 |
| 147 | mc_jump | 2e narrow guard K=8 C=121: shard_below<91>(n) => n < 2^91 for reachable n <= 2^C - 2 | n <= 2^121 - 2 | pair cutoff test L179-183 | PROVED | PROVED | 0.0 |
| 148 | mc_jump | 2e narrow guard K=8 C=122: shard_below<91>(n) => n < 2^91 for reachable n <= 2^C - 2 | n <= 2^122 - 2 | pair cutoff test L179-183 | PROVED | PROVED | 0.0 |
| 149 | mc_jump | 2e narrow guard K=8 C=123: shard_below<91>(n) => n < 2^91 for reachable n <= 2^C - 2 | n <= 2^123 - 2 | pair cutoff test L179-183 | PROVED | PROVED | 0.0 |
| 150 | mc_jump | 2d jump3 (narrow) K=8 GN=91 f=0: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^91, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.09 |
| 151 | mc_jump | 2d jump3 (narrow) K=8 GN=91 f=1: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^91, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.21 |
| 152 | mc_jump | 2d jump3 (narrow) K=8 GN=91 f=2: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^91, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.79 |
| 153 | mc_jump | 2d jump3 (narrow) K=8 GN=91 f=3: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^91, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.51 |
| 154 | mc_jump | 2d jump3 (narrow) K=8 GN=91 f=4: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^91, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.71 |
| 155 | mc_jump | 2d jump3 (narrow) K=8 GN=91 f=5: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^91, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 1.25 |
| 156 | mc_jump | 2d jump3 (narrow) K=8 GN=91 f=6: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^91, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.67 |
| 157 | mc_jump | 2d jump3 (narrow) K=8 GN=91 f=7: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^91, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.61 |
| 158 | mc_jump | 2d jump3 (narrow) K=8 GN=91 f=8: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^91, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.92 |
| 159 | mc_jump | 2c jump4 K=8 C=97 f=0: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.35 |
| 160 | mc_jump | 2c jump4 K=8 C=97 f=1: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.54 |
| 161 | mc_jump | 2c jump4 K=8 C=97 f=2: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.95 |
| 162 | mc_jump | 2c jump4 K=8 C=97 f=3: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.82 |
| 163 | mc_jump | 2c jump4 K=8 C=97 f=4: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 2.45 |
| 164 | mc_jump | 2c jump4 K=8 C=97 f=5: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 2.4 |
| 165 | mc_jump | 2c jump4 K=8 C=97 f=6: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 2.58 |
| 166 | mc_jump | 2c jump4 K=8 C=97 f=7: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.51 |
| 167 | mc_jump | 2c jump4 K=8 C=97 f=8: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.01 |
| 168 | mc_jump | 2c jump4 K=8 C=100 f=0: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.16 |
| 169 | mc_jump | 2c jump4 K=8 C=100 f=1: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.5 |
| 170 | mc_jump | 2c jump4 K=8 C=100 f=2: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.82 |
| 171 | mc_jump | 2c jump4 K=8 C=100 f=3: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.55 |
| 172 | mc_jump | 2c jump4 K=8 C=100 f=4: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.16 |
| 173 | mc_jump | 2c jump4 K=8 C=100 f=5: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.63 |
| 174 | mc_jump | 2c jump4 K=8 C=100 f=6: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.17 |
| 175 | mc_jump | 2c jump4 K=8 C=100 f=7: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.82 |
| 176 | mc_jump | 2c jump4 K=8 C=100 f=8: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 2.28 |
| 177 | mc_jump | 2c jump4 K=8 C=106 f=0: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.13 |
| 178 | mc_jump | 2c jump4 K=8 C=106 f=1: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.62 |
| 179 | mc_jump | 2c jump4 K=8 C=106 f=2: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.27 |
| 180 | mc_jump | 2c jump4 K=8 C=106 f=3: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.31 |
| 181 | mc_jump | 2c jump4 K=8 C=106 f=4: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.59 |
| 182 | mc_jump | 2c jump4 K=8 C=106 f=5: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.22 |
| 183 | mc_jump | 2c jump4 K=8 C=106 f=6: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 3.18 |
| 184 | mc_jump | 2c jump4 K=8 C=106 f=7: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.24 |
| 185 | mc_jump | 2c jump4 K=8 C=106 f=8: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.56 |
| 186 | mc_jump | 2c jump4 K=8 C=110 f=0: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.09 |
| 187 | mc_jump | 2c jump4 K=8 C=110 f=1: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.88 |
| 188 | mc_jump | 2c jump4 K=8 C=110 f=2: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.73 |
| 189 | mc_jump | 2c jump4 K=8 C=110 f=3: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 2.21 |
| 190 | mc_jump | 2c jump4 K=8 C=110 f=4: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 2.22 |
| 191 | mc_jump | 2c jump4 K=8 C=110 f=5: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 2.29 |
| 192 | mc_jump | 2c jump4 K=8 C=110 f=6: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.33 |
| 193 | mc_jump | 2c jump4 K=8 C=110 f=7: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 2.15 |
| 194 | mc_jump | 2c jump4 K=8 C=110 f=8: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.05 |
| 195 | mc_jump | 2c jump4 K=8 C=123 f=0: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.2 |
| 196 | mc_jump | 2c jump4 K=8 C=123 f=1: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.02 |
| 197 | mc_jump | 2c jump4 K=8 C=123 f=2: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.9 |
| 198 | mc_jump | 2c jump4 K=8 C=123 f=3: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.72 |
| 199 | mc_jump | 2c jump4 K=8 C=123 f=4: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.4 |
| 200 | mc_jump | 2c jump4 K=8 C=123 f=5: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 2.62 |
| 201 | mc_jump | 2c jump4 K=8 C=123 f=6: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.69 |
| 202 | mc_jump | 2c jump4 K=8 C=123 f=7: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.89 |
| 203 | mc_jump | 2c jump4 K=8 C=123 f=8: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 3.92 |
| 204 | mc_jump | 2e narrow guard K=13: shard_below<88>(n) => top == 0, all 128-bit n<br>cex: lo=0x0, mid=0x0, hi=0x0, top=0xff000000 | none | L379 | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.0 |
| 205 | mc_jump | 2e narrow guard K=13: shard_below<88>(n) <=> n < 2^88, for n < 2^120 | n < 2^120 | see 4: reachable n < 2^C - 1 or seed bound | PROVED | PROVED | 0.0 |
| 206 | mc_jump | 2e narrow guard K=13 C=100: shard_below<88>(n) => n < 2^88 for reachable n <= 2^C - 2 | n <= 2^100 - 2 | pair cutoff test L179-183 | PROVED | PROVED | 0.0 |
| 207 | mc_jump | 2e narrow guard K=13 C=110: shard_below<88>(n) => n < 2^88 for reachable n <= 2^C - 2 | n <= 2^110 - 2 | pair cutoff test L179-183 | PROVED | PROVED | 0.0 |
| 208 | mc_jump | 2e narrow guard K=13 C=119: shard_below<88>(n) => n < 2^88 for reachable n <= 2^C - 2 | n <= 2^119 - 2 | pair cutoff test L179-183 | PROVED | PROVED | 0.0 |
| 209 | mc_jump | 2e narrow guard K=13 C=120: shard_below<88>(n) => n < 2^88 for reachable n <= 2^C - 2 | n <= 2^120 - 2 | pair cutoff test L179-183 | PROVED | PROVED | 0.0 |
| 210 | mc_jump | 2e narrow guard K=13 C=121: shard_below<88>(n) => n < 2^88 for reachable n <= 2^C - 2<br>cex: lo=0x0, mid=0x0, hi=0x0, top=0x1000000 | n <= 2^121 - 2 | pair cutoff test L179-183 | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.0 |
| 211 | mc_jump | 2e narrow guard K=13 C=122: shard_below<88>(n) => n < 2^88 for reachable n <= 2^C - 2<br>cex: lo=0x0, mid=0x0, hi=0x0, top=0x2000000 | n <= 2^122 - 2 | pair cutoff test L179-183 | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.01 |
| 212 | mc_jump | 2e narrow guard K=13 C=123: shard_below<88>(n) => n < 2^88 for reachable n <= 2^C - 2<br>cex: lo=0x0, mid=0x0, hi=0x0, top=0x4000000 | n <= 2^123 - 2 | pair cutoff test L179-183 | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.01 |
| 213 | mc_jump | 2d jump3 (narrow) K=13 GN=88 f=0: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^88, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.04 |
| 214 | mc_jump | 2d jump3 (narrow) K=13 GN=88 f=1: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^88, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.2 |
| 215 | mc_jump | 2d jump3 (narrow) K=13 GN=88 f=2: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^88, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.15 |
| 216 | mc_jump | 2d jump3 (narrow) K=13 GN=88 f=3: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^88, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.45 |
| 217 | mc_jump | 2d jump3 (narrow) K=13 GN=88 f=4: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^88, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.24 |
| 218 | mc_jump | 2d jump3 (narrow) K=13 GN=88 f=5: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^88, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 1.43 |
| 219 | mc_jump | 2d jump3 (narrow) K=13 GN=88 f=6: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^88, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.53 |
| 220 | mc_jump | 2d jump3 (narrow) K=13 GN=88 f=7: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^88, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.4 |
| 221 | mc_jump | 2d jump3 (narrow) K=13 GN=88 f=8: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^88, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.22 |
| 222 | mc_jump | 2d jump3 (narrow) K=13 GN=88 f=9: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^88, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.18 |
| 223 | mc_jump | 2d jump3 (narrow) K=13 GN=88 f=10: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^88, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.69 |
| 224 | mc_jump | 2d jump3 (narrow) K=13 GN=88 f=11: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^88, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.77 |
| 225 | mc_jump | 2d jump3 (narrow) K=13 GN=88 f=12: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^88, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.19 |
| 226 | mc_jump | 2d jump3 (narrow) K=13 GN=88 f=13: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^88, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.57 |
| 227 | mc_jump | 2c jump4 K=13 C=97 f=0: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.24 |
| 228 | mc_jump | 2c jump4 K=13 C=97 f=1: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.66 |
| 229 | mc_jump | 2c jump4 K=13 C=97 f=2: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.14 |
| 230 | mc_jump | 2c jump4 K=13 C=97 f=3: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.53 |
| 231 | mc_jump | 2c jump4 K=13 C=97 f=4: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.07 |
| 232 | mc_jump | 2c jump4 K=13 C=97 f=5: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 3.96 |
| 233 | mc_jump | 2c jump4 K=13 C=97 f=6: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.07 |
| 234 | mc_jump | 2c jump4 K=13 C=97 f=7: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.24 |
| 235 | mc_jump | 2c jump4 K=13 C=97 f=8: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.89 |
| 236 | mc_jump | 2c jump4 K=13 C=97 f=9: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.64 |
| 237 | mc_jump | 2c jump4 K=13 C=97 f=10: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 3.51 |
| 238 | mc_jump | 2c jump4 K=13 C=97 f=11: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.63 |
| 239 | mc_jump | 2c jump4 K=13 C=97 f=12: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.45 |
| 240 | mc_jump | 2c jump4 K=13 C=97 f=13: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.89 |
| 241 | mc_jump | 2c jump4 K=13 C=100 f=0: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.22 |
| 242 | mc_jump | 2c jump4 K=13 C=100 f=1: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.68 |
| 243 | mc_jump | 2c jump4 K=13 C=100 f=2: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.9 |
| 244 | mc_jump | 2c jump4 K=13 C=100 f=3: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.96 |
| 245 | mc_jump | 2c jump4 K=13 C=100 f=4: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.61 |
| 246 | mc_jump | 2c jump4 K=13 C=100 f=5: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.41 |
| 247 | mc_jump | 2c jump4 K=13 C=100 f=6: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.55 |
| 248 | mc_jump | 2c jump4 K=13 C=100 f=7: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.51 |
| 249 | mc_jump | 2c jump4 K=13 C=100 f=8: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.54 |
| 250 | mc_jump | 2c jump4 K=13 C=100 f=9: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.96 |
| 251 | mc_jump | 2c jump4 K=13 C=100 f=10: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.79 |
| 252 | mc_jump | 2c jump4 K=13 C=100 f=11: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.74 |
| 253 | mc_jump | 2c jump4 K=13 C=100 f=12: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.81 |
| 254 | mc_jump | 2c jump4 K=13 C=100 f=13: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.83 |
| 255 | mc_jump | 2c jump4 K=13 C=106 f=0: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.21 |
| 256 | mc_jump | 2c jump4 K=13 C=106 f=1: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.09 |
| 257 | mc_jump | 2c jump4 K=13 C=106 f=2: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.07 |
| 258 | mc_jump | 2c jump4 K=13 C=106 f=3: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.28 |
| 259 | mc_jump | 2c jump4 K=13 C=106 f=4: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.52 |
| 260 | mc_jump | 2c jump4 K=13 C=106 f=5: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.72 |
| 261 | mc_jump | 2c jump4 K=13 C=106 f=6: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.89 |
| 262 | mc_jump | 2c jump4 K=13 C=106 f=7: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.42 |
| 263 | mc_jump | 2c jump4 K=13 C=106 f=8: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.64 |
| 264 | mc_jump | 2c jump4 K=13 C=106 f=9: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.37 |
| 265 | mc_jump | 2c jump4 K=13 C=106 f=10: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 2.75 |
| 266 | mc_jump | 2c jump4 K=13 C=106 f=11: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.63 |
| 267 | mc_jump | 2c jump4 K=13 C=106 f=12: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.65 |
| 268 | mc_jump | 2c jump4 K=13 C=106 f=13: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.4 |
| 269 | mc_jump | 2c jump4 K=13 C=110 f=0: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.2 |
| 270 | mc_jump | 2c jump4 K=13 C=110 f=1: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.65 |
| 271 | mc_jump | 2c jump4 K=13 C=110 f=2: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.38 |
| 272 | mc_jump | 2c jump4 K=13 C=110 f=3: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.33 |
| 273 | mc_jump | 2c jump4 K=13 C=110 f=4: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.46 |
| 274 | mc_jump | 2c jump4 K=13 C=110 f=5: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.53 |
| 275 | mc_jump | 2c jump4 K=13 C=110 f=6: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 5.04 |
| 276 | mc_jump | 2c jump4 K=13 C=110 f=7: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.32 |
| 277 | mc_jump | 2c jump4 K=13 C=110 f=8: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.88 |
| 278 | mc_jump | 2c jump4 K=13 C=110 f=9: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.64 |
| 279 | mc_jump | 2c jump4 K=13 C=110 f=10: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.79 |
| 280 | mc_jump | 2c jump4 K=13 C=110 f=11: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.87 |
| 281 | mc_jump | 2c jump4 K=13 C=110 f=12: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 3.21 |
| 282 | mc_jump | 2c jump4 K=13 C=110 f=13: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 3.04 |
| 283 | mc_jump | 2c jump4 K=13 C=123 f=0: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.34 |
| 284 | mc_jump | 2c jump4 K=13 C=123 f=1: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.72 |
| 285 | mc_jump | 2c jump4 K=13 C=123 f=2: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.53 |
| 286 | mc_jump | 2c jump4 K=13 C=123 f=3: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.43 |
| 287 | mc_jump | 2c jump4 K=13 C=123 f=4: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 3.38 |
| 288 | mc_jump | 2c jump4 K=13 C=123 f=5: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.46 |
| 289 | mc_jump | 2c jump4 K=13 C=123 f=6: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.53 |
| 290 | mc_jump | 2c jump4 K=13 C=123 f=7: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.71 |
| 291 | mc_jump | 2c jump4 K=13 C=123 f=8: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.99 |
| 292 | mc_jump | 2c jump4 K=13 C=123 f=9: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.88 |
| 293 | mc_jump | 2c jump4 K=13 C=123 f=10: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 2.75 |
| 294 | mc_jump | 2c jump4 K=13 C=123 f=11: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.45 |
| 295 | mc_jump | 2c jump4 K=13 C=123 f=12: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.86 |
| 296 | mc_jump | 2c jump4 K=13 C=123 f=13: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.79 |
| 297 | mc_jump | 2e narrow guard K=15: shard_below<87>(n) => top == 0, all 128-bit n<br>cex: lo=0x0, mid=0x0, hi=0x0, top=0xff800000 | none | L379 | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.0 |
| 298 | mc_jump | 2e narrow guard K=15: shard_below<87>(n) <=> n < 2^87, for n < 2^119 | n < 2^119 | see 4: reachable n < 2^C - 1 or seed bound | PROVED | PROVED | 0.0 |
| 299 | mc_jump | 2e narrow guard K=15 C=100: shard_below<87>(n) => n < 2^87 for reachable n <= 2^C - 2 | n <= 2^100 - 2 | pair cutoff test L179-183 | PROVED | PROVED | 0.0 |
| 300 | mc_jump | 2e narrow guard K=15 C=110: shard_below<87>(n) => n < 2^87 for reachable n <= 2^C - 2 | n <= 2^110 - 2 | pair cutoff test L179-183 | PROVED | PROVED | 0.01 |
| 301 | mc_jump | 2e narrow guard K=15 C=119: shard_below<87>(n) => n < 2^87 for reachable n <= 2^C - 2 | n <= 2^119 - 2 | pair cutoff test L179-183 | PROVED | PROVED | 0.0 |
| 302 | mc_jump | 2e narrow guard K=15 C=120: shard_below<87>(n) => n < 2^87 for reachable n <= 2^C - 2<br>cex: lo=0x0, mid=0x0, hi=0x0, top=0x800000 | n <= 2^120 - 2 | pair cutoff test L179-183 | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.0 |
| 303 | mc_jump | 2e narrow guard K=15 C=121: shard_below<87>(n) => n < 2^87 for reachable n <= 2^C - 2<br>cex: lo=0x0, mid=0x0, hi=0x0, top=0x800000 | n <= 2^121 - 2 | pair cutoff test L179-183 | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.01 |
| 304 | mc_jump | 2e narrow guard K=15 C=122: shard_below<87>(n) => n < 2^87 for reachable n <= 2^C - 2<br>cex: lo=0x0, mid=0x0, hi=0x0, top=0x1000000 | n <= 2^122 - 2 | pair cutoff test L179-183 | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.02 |
| 305 | mc_jump | 2e narrow guard K=15 C=123: shard_below<87>(n) => n < 2^87 for reachable n <= 2^C - 2<br>cex: lo=0x0, mid=0x0, hi=0x0, top=0x2000000 | n <= 2^123 - 2 | pair cutoff test L179-183 | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.01 |
| 306 | mc_jump | 2d jump3 (narrow) K=15 GN=87 f=0: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^87, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.08 |
| 307 | mc_jump | 2d jump3 (narrow) K=15 GN=87 f=1: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^87, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.58 |
| 308 | mc_jump | 2d jump3 (narrow) K=15 GN=87 f=2: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^87, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.53 |
| 309 | mc_jump | 2d jump3 (narrow) K=15 GN=87 f=3: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^87, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.54 |
| 310 | mc_jump | 2d jump3 (narrow) K=15 GN=87 f=4: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^87, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.8 |
| 311 | mc_jump | 2d jump3 (narrow) K=15 GN=87 f=5: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^87, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 1.12 |
| 312 | mc_jump | 2d jump3 (narrow) K=15 GN=87 f=6: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^87, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.9 |
| 313 | mc_jump | 2d jump3 (narrow) K=15 GN=87 f=7: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^87, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.69 |
| 314 | mc_jump | 2d jump3 (narrow) K=15 GN=87 f=8: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^87, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.83 |
| 315 | mc_jump | 2d jump3 (narrow) K=15 GN=87 f=9: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^87, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 1.06 |
| 316 | mc_jump | 2d jump3 (narrow) K=15 GN=87 f=10: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^87, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.44 |
| 317 | mc_jump | 2d jump3 (narrow) K=15 GN=87 f=11: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^87, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.12 |
| 318 | mc_jump | 2d jump3 (narrow) K=15 GN=87 f=12: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^87, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.18 |
| 319 | mc_jump | 2d jump3 (narrow) K=15 GN=87 f=13: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^87, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.45 |
| 320 | mc_jump | 2d jump3 (narrow) K=15 GN=87 f=14: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^87, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.21 |
| 321 | mc_jump | 2d jump3 (narrow) K=15 GN=87 f=15: == 3^f (n>>K) + d < 2^96, top stays 0 | n < 2^87, d <= 3^f - 1 | L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e) | PROVED | PROVED | 0.54 |
| 322 | mc_jump | 2c jump4 K=15 C=97 f=0: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.37 |
| 323 | mc_jump | 2c jump4 K=15 C=97 f=1: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.64 |
| 324 | mc_jump | 2c jump4 K=15 C=97 f=2: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.06 |
| 325 | mc_jump | 2c jump4 K=15 C=97 f=3: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 2.06 |
| 326 | mc_jump | 2c jump4 K=15 C=97 f=4: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.03 |
| 327 | mc_jump | 2c jump4 K=15 C=97 f=5: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.34 |
| 328 | mc_jump | 2c jump4 K=15 C=97 f=6: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.46 |
| 329 | mc_jump | 2c jump4 K=15 C=97 f=7: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 2.27 |
| 330 | mc_jump | 2c jump4 K=15 C=97 f=8: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.74 |
| 331 | mc_jump | 2c jump4 K=15 C=97 f=9: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.86 |
| 332 | mc_jump | 2c jump4 K=15 C=97 f=10: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 4.34 |
| 333 | mc_jump | 2c jump4 K=15 C=97 f=11: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.74 |
| 334 | mc_jump | 2c jump4 K=15 C=97 f=12: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.92 |
| 335 | mc_jump | 2c jump4 K=15 C=97 f=13: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.76 |
| 336 | mc_jump | 2c jump4 K=15 C=97 f=14: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.35 |
| 337 | mc_jump | 2c jump4 K=15 C=97 f=15: == 3^f (n>>K) + d, +1 < 2^C | n < 2^87, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.35 |
| 338 | mc_jump | 2c jump4 K=15 C=100 f=0: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.08 |
| 339 | mc_jump | 2c jump4 K=15 C=100 f=1: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.51 |
| 340 | mc_jump | 2c jump4 K=15 C=100 f=2: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.64 |
| 341 | mc_jump | 2c jump4 K=15 C=100 f=3: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.94 |
| 342 | mc_jump | 2c jump4 K=15 C=100 f=4: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.88 |
| 343 | mc_jump | 2c jump4 K=15 C=100 f=5: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.99 |
| 344 | mc_jump | 2c jump4 K=15 C=100 f=6: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.89 |
| 345 | mc_jump | 2c jump4 K=15 C=100 f=7: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.4 |
| 346 | mc_jump | 2c jump4 K=15 C=100 f=8: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.93 |
| 347 | mc_jump | 2c jump4 K=15 C=100 f=9: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.83 |
| 348 | mc_jump | 2c jump4 K=15 C=100 f=10: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.31 |
| 349 | mc_jump | 2c jump4 K=15 C=100 f=11: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.99 |
| 350 | mc_jump | 2c jump4 K=15 C=100 f=12: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.7 |
| 351 | mc_jump | 2c jump4 K=15 C=100 f=13: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.32 |
| 352 | mc_jump | 2c jump4 K=15 C=100 f=14: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.49 |
| 353 | mc_jump | 2c jump4 K=15 C=100 f=15: == 3^f (n>>K) + d, +1 < 2^C | n < 2^90, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.51 |
| 354 | mc_jump | 2c jump4 K=15 C=106 f=0: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.37 |
| 355 | mc_jump | 2c jump4 K=15 C=106 f=1: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.47 |
| 356 | mc_jump | 2c jump4 K=15 C=106 f=2: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.66 |
| 357 | mc_jump | 2c jump4 K=15 C=106 f=3: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.88 |
| 358 | mc_jump | 2c jump4 K=15 C=106 f=4: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.17 |
| 359 | mc_jump | 2c jump4 K=15 C=106 f=5: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.9 |
| 360 | mc_jump | 2c jump4 K=15 C=106 f=6: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.54 |
| 361 | mc_jump | 2c jump4 K=15 C=106 f=7: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.64 |
| 362 | mc_jump | 2c jump4 K=15 C=106 f=8: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.02 |
| 363 | mc_jump | 2c jump4 K=15 C=106 f=9: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.58 |
| 364 | mc_jump | 2c jump4 K=15 C=106 f=10: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.98 |
| 365 | mc_jump | 2c jump4 K=15 C=106 f=11: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.0 |
| 366 | mc_jump | 2c jump4 K=15 C=106 f=12: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.49 |
| 367 | mc_jump | 2c jump4 K=15 C=106 f=13: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.87 |
| 368 | mc_jump | 2c jump4 K=15 C=106 f=14: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.44 |
| 369 | mc_jump | 2c jump4 K=15 C=106 f=15: == 3^f (n>>K) + d, +1 < 2^C | n < 2^96, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.64 |
| 370 | mc_jump | 2c jump4 K=15 C=110 f=0: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.14 |
| 371 | mc_jump | 2c jump4 K=15 C=110 f=1: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.44 |
| 372 | mc_jump | 2c jump4 K=15 C=110 f=2: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.44 |
| 373 | mc_jump | 2c jump4 K=15 C=110 f=3: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.54 |
| 374 | mc_jump | 2c jump4 K=15 C=110 f=4: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.38 |
| 375 | mc_jump | 2c jump4 K=15 C=110 f=5: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.24 |
| 376 | mc_jump | 2c jump4 K=15 C=110 f=6: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.6 |
| 377 | mc_jump | 2c jump4 K=15 C=110 f=7: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.3 |
| 378 | mc_jump | 2c jump4 K=15 C=110 f=8: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 2.28 |
| 379 | mc_jump | 2c jump4 K=15 C=110 f=9: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 2.96 |
| 380 | mc_jump | 2c jump4 K=15 C=110 f=10: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.17 |
| 381 | mc_jump | 2c jump4 K=15 C=110 f=11: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.79 |
| 382 | mc_jump | 2c jump4 K=15 C=110 f=12: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.77 |
| 383 | mc_jump | 2c jump4 K=15 C=110 f=13: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.46 |
| 384 | mc_jump | 2c jump4 K=15 C=110 f=14: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 3.04 |
| 385 | mc_jump | 2c jump4 K=15 C=110 f=15: == 3^f (n>>K) + d, +1 < 2^C | n < 2^100, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.81 |
| 386 | mc_jump | 2c jump4 K=15 C=123 f=0: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.2 |
| 387 | mc_jump | 2c jump4 K=15 C=123 f=1: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.73 |
| 388 | mc_jump | 2c jump4 K=15 C=123 f=2: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.51 |
| 389 | mc_jump | 2c jump4 K=15 C=123 f=3: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.17 |
| 390 | mc_jump | 2c jump4 K=15 C=123 f=4: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 2.62 |
| 391 | mc_jump | 2c jump4 K=15 C=123 f=5: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 4.41 |
| 392 | mc_jump | 2c jump4 K=15 C=123 f=6: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.49 |
| 393 | mc_jump | 2c jump4 K=15 C=123 f=7: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.47 |
| 394 | mc_jump | 2c jump4 K=15 C=123 f=8: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 3.14 |
| 395 | mc_jump | 2c jump4 K=15 C=123 f=9: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.13 |
| 396 | mc_jump | 2c jump4 K=15 C=123 f=10: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.79 |
| 397 | mc_jump | 2c jump4 K=15 C=123 f=11: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 2.15 |
| 398 | mc_jump | 2c jump4 K=15 C=123 f=12: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.95 |
| 399 | mc_jump | 2c jump4 K=15 C=123 f=13: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 0.87 |
| 400 | mc_jump | 2c jump4 K=15 C=123 f=14: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 2.12 |
| 401 | mc_jump | 2c jump4 K=15 C=123 f=15: == 3^f (n>>K) + d, +1 < 2^C | n < 2^113, d <= 3^f - 1 | L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3) | PROVED | PROVED | 1.71 |
| 402 | mc_jump | 2f static_assert L341 (JUMP_NARROW_BITS <= C - 10, unconditional with jumps) needs C >= 101 at K=8, 100 at K=9, 100 at K=10, 99 at K=11, 98 at K=12, 98 at K=13, 97 at K=14, 97 at K=15 |  |  | INFO | INFO | 0.0 |
| 403 | mc_misc | 3 shard_less(n, limit) == (n < limit) | all n (128-bit), limit (96-bit) | - | PROVED | PROVED | 0.17 |
| 404 | mc_misc | 3 shard_less3(n, limit) == (n < limit) given n.top == 0 | n.top == 0 | L379 narrow guard + 2d (result < 2^96); window_exit<true> L366-368 | PROVED | PROVED | 0.13 |
| 405 | mc_misc | 3 shard_less3 without n.top == 0 (expected to fail)<br>cex: n=0xffffffff00000000c0000000000c0002, limit=0xffffffffffffffff20000003 | none | - | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.09 |
| 406 | mc_misc | 3 shard_below<87>(n) == (n < 2^87), all 128-bit n<br>cex: lo=0x0, mid=0x0, hi=0x0, top=0x800000 | none | - | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.01 |
| 407 | mc_misc | 3 shard_below<87>(n) == (n < 2^87) for n < 2^119 | n < 2^119 | - | PROVED | PROVED | 0.0 |
| 408 | mc_misc | 3 shard_below<87> (C=97 guard) exact on reachable n <= max(2^97-2, 2^112-1) | n <= 0xffffffffffffffffffffffffffff | cutoff test L179-183 / seed bound (sec. 4) | PROVED | PROVED | 0.0 |
| 409 | mc_misc | 3 shard_below<88>(n) == (n < 2^88), all 128-bit n<br>cex: lo=0x0, mid=0x0, hi=0x0, top=0x80000000 | none | - | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.01 |
| 410 | mc_misc | 3 shard_below<88>(n) == (n < 2^88) for n < 2^120 | n < 2^120 | - | PROVED | PROVED | 0.0 |
| 411 | mc_misc | 3 shard_below<90>(n) == (n < 2^90), all 128-bit n<br>cex: lo=0x0, mid=0x0, hi=0x0, top=0x80000000 | none | - | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.01 |
| 412 | mc_misc | 3 shard_below<90>(n) == (n < 2^90) for n < 2^122 | n < 2^122 | - | PROVED | PROVED | 0.0 |
| 413 | mc_misc | 3 shard_below<90> (C=100 guard) exact on reachable n <= max(2^100-2, 2^112-1) | n <= 0xffffffffffffffffffffffffffff | cutoff test L179-183 / seed bound (sec. 4) | PROVED | PROVED | 0.0 |
| 414 | mc_misc | 3 shard_below<91>(n) == (n < 2^91), all 128-bit n<br>cex: lo=0x0, mid=0x0, hi=0x0, top=0x80000000 | none | - | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.01 |
| 415 | mc_misc | 3 shard_below<91>(n) == (n < 2^91) for n < 2^123 | n < 2^123 | - | PROVED | PROVED | 0.0 |
| 416 | mc_misc | 3 shard_below<96>(n) == (n < 2^96), all 128-bit n<br>cex: lo=0x0, mid=0x0, hi=0x80000000, top=0x0 | none | - | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.01 |
| 417 | mc_misc | 3 shard_below<96>(n) == (n < 2^96) for n < 2^128<br>cex: lo=0x0, mid=0x0, hi=0x80000000, top=0x0 | n < 2^128 | - | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.01 |
| 418 | mc_misc | 3 shard_below<96> (C=106 guard) exact on reachable n <= max(2^106-2, 2^112-1)<br>cex: lo=0x0, mid=0x0, hi=0x80000000, top=0x0 | n <= 0xffffffffffffffffffffffffffff | cutoff test L179-183 / seed bound (sec. 4) | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.01 |
| 419 | mc_misc | 3 shard_below<100>(n) == (n < 2^100), all 128-bit n | none | - | PROVED | PROVED | 0.0 |
| 420 | mc_misc | 3 shard_below<100> (C=110 guard) exact on reachable n <= max(2^110-2, 2^112-1) | n <= 0xffffffffffffffffffffffffffff | cutoff test L179-183 / seed bound (sec. 4) | PROVED | PROVED | 0.0 |
| 421 | mc_misc | 3 shard_below<113>(n) == (n < 2^113), all 128-bit n | none | - | PROVED | PROVED | 0.0 |
| 422 | mc_misc | 3 shard_below<113> (C=123 guard) exact on reachable n <= max(2^123-2, 2^112-1) | n <= 0x7fffffffffffffffffffffffffffffe | cutoff test L179-183 / seed bound (sec. 4) | PROVED | PROVED | 0.0 |
| 423 | mc_misc | 3 window_exit<true> == ((n >> q) < s - 1) with the CPU's q | n.top == 0 | narrow: L379 guard (see 2e) | PROVED | PROVED | 0.54 |
| 424 | mc_misc | 3 window_exit<false> == ((n >> q) < s - 1) with the CPU's q | all | - | PROVED | PROVED | 0.98 |
| 425 | mc_misc | 3 merge exits on (GPU L314) <=> start >= 64 (CPU search3 cu:1549), M=2<br>cex: base=0x1, high=0xb | 1 <= base < 2^M, high < 2^28 | - | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.03 |
| 426 | mc_misc | 3 merge exits on (GPU L314) <=> start >= 64 (CPU search3 cu:1549), M=3<br>cex: base=0x1, high=0x1 | 1 <= base < 2^M, high < 2^28 | - | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.02 |
| 427 | mc_misc | 3 merge exits on (GPU L314) <=> start >= 64 (CPU search3 cu:1549), M=4<br>cex: base=0x1, high=0x2 | 1 <= base < 2^M, high < 2^28 | - | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.02 |
| 428 | mc_misc | 3 merge exits on (GPU L314) <=> start >= 64 (CPU search3 cu:1549), M=5<br>cex: base=0x1, high=0x1 | 1 <= base < 2^M, high < 2^28 | - | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.02 |
| 429 | mc_misc | 3 merge exits on (GPU L314) <=> start >= 64 (CPU search3 cu:1549), M=6 | 1 <= base < 2^M, high < 2^28 | - | PROVED | PROVED | 0.02 |
| 430 | mc_misc | 3 merge exits on (GPU L314) <=> start >= 64 (CPU search3 cu:1549), M=7 | 1 <= base < 2^M, high < 2^28 | - | PROVED | PROVED | 0.02 |
| 431 | mc_misc | 3 merge exits on (GPU L314) <=> start >= 64 (CPU search3 cu:1549), M=8 | 1 <= base < 2^M, high < 2^28 | - | PROVED | PROVED | 0.02 |
| 432 | mc_misc | 3 merge exits on (GPU L314) <=> start >= 64 (CPU search3 cu:1549), M=22 | 1 <= base < 2^M, high < 2^28 | - | PROVED | PROVED | 0.02 |
| 433 | mc_misc | 3 merge exits on (GPU L314) <=> start >= 64 (CPU search3 cu:1549), M=40 | 1 <= base < 2^M, high < 2^28 | - | PROVED | PROVED | 0.02 |
| 434 | mc_misc | 3 merge exits on (GPU L314) <=> start >= 64 (CPU search3 cu:1549), M=62 | 1 <= base < 2^M, high < 2^28 | - | PROVED | PROVED | 0.02 |
| 435 | mc_misc | 3 make_shard_start M=2 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 436 | mc_misc | 3 shard_minus_one M=2: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.06 |
| 437 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=2 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 438 | mc_misc | 3 make_shard_start M=3 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 439 | mc_misc | 3 shard_minus_one M=3: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.09 |
| 440 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=3 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 441 | mc_misc | 3 make_shard_start M=4 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 442 | mc_misc | 3 shard_minus_one M=4: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.07 |
| 443 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=4 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 444 | mc_misc | 3 make_shard_start M=5 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 445 | mc_misc | 3 shard_minus_one M=5: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.09 |
| 446 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=5 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 447 | mc_misc | 3 make_shard_start M=6 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 448 | mc_misc | 3 shard_minus_one M=6: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.09 |
| 449 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=6 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 450 | mc_misc | 3 make_shard_start M=7 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 451 | mc_misc | 3 shard_minus_one M=7: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.07 |
| 452 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=7 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 453 | mc_misc | 3 make_shard_start M=8 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 454 | mc_misc | 3 shard_minus_one M=8: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.09 |
| 455 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=8 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 456 | mc_misc | 3 make_shard_start M=9 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 457 | mc_misc | 3 shard_minus_one M=9: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.1 |
| 458 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=9 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 459 | mc_misc | 3 make_shard_start M=10 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 460 | mc_misc | 3 shard_minus_one M=10: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.09 |
| 461 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=10 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 462 | mc_misc | 3 make_shard_start M=11 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 463 | mc_misc | 3 shard_minus_one M=11: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.11 |
| 464 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=11 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 465 | mc_misc | 3 make_shard_start M=12 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 466 | mc_misc | 3 shard_minus_one M=12: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.09 |
| 467 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=12 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 468 | mc_misc | 3 make_shard_start M=13 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 469 | mc_misc | 3 shard_minus_one M=13: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.06 |
| 470 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=13 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 471 | mc_misc | 3 make_shard_start M=14 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 472 | mc_misc | 3 shard_minus_one M=14: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.09 |
| 473 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=14 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 474 | mc_misc | 3 make_shard_start M=15 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 475 | mc_misc | 3 shard_minus_one M=15: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.11 |
| 476 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=15 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.04 |
| 477 | mc_misc | 3 make_shard_start M=16 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 478 | mc_misc | 3 shard_minus_one M=16: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.1 |
| 479 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=16 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 480 | mc_misc | 3 make_shard_start M=17 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 481 | mc_misc | 3 shard_minus_one M=17: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.08 |
| 482 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=17 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 483 | mc_misc | 3 make_shard_start M=18 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 484 | mc_misc | 3 shard_minus_one M=18: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.09 |
| 485 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=18 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 486 | mc_misc | 3 make_shard_start M=19 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 487 | mc_misc | 3 shard_minus_one M=19: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.08 |
| 488 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=19 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 489 | mc_misc | 3 make_shard_start M=20 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 490 | mc_misc | 3 shard_minus_one M=20: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.08 |
| 491 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=20 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 492 | mc_misc | 3 make_shard_start M=21 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 493 | mc_misc | 3 shard_minus_one M=21: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.09 |
| 494 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=21 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 495 | mc_misc | 3 make_shard_start M=22 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 496 | mc_misc | 3 shard_minus_one M=22: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.07 |
| 497 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=22 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 498 | mc_misc | 3 make_shard_start M=23 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 499 | mc_misc | 3 shard_minus_one M=23: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.1 |
| 500 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=23 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 501 | mc_misc | 3 make_shard_start M=24 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 502 | mc_misc | 3 shard_minus_one M=24: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.13 |
| 503 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=24 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.04 |
| 504 | mc_misc | 3 make_shard_start M=25 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 505 | mc_misc | 3 shard_minus_one M=25: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.06 |
| 506 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=25 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 507 | mc_misc | 3 make_shard_start M=26 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 508 | mc_misc | 3 shard_minus_one M=26: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.09 |
| 509 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=26 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 510 | mc_misc | 3 make_shard_start M=27 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 511 | mc_misc | 3 shard_minus_one M=27: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.09 |
| 512 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=27 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 513 | mc_misc | 3 make_shard_start M=28 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 514 | mc_misc | 3 shard_minus_one M=28: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.11 |
| 515 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=28 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 516 | mc_misc | 3 make_shard_start M=29 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 517 | mc_misc | 3 shard_minus_one M=29: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.1 |
| 518 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=29 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 519 | mc_misc | 3 make_shard_start M=30 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 520 | mc_misc | 3 shard_minus_one M=30: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.09 |
| 521 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=30 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 522 | mc_misc | 3 make_shard_start M=31 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 523 | mc_misc | 3 shard_minus_one M=31: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.1 |
| 524 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=31 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.04 |
| 525 | mc_misc | 3 make_shard_start M=32 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 526 | mc_misc | 3 shard_minus_one M=32: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.14 |
| 527 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=32 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 528 | mc_misc | 3 make_shard_start M=33 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 529 | mc_misc | 3 shard_minus_one M=33: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.1 |
| 530 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=33 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 531 | mc_misc | 3 make_shard_start M=34 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 532 | mc_misc | 3 shard_minus_one M=34: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.08 |
| 533 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=34 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 534 | mc_misc | 3 make_shard_start M=35 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 535 | mc_misc | 3 shard_minus_one M=35: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.09 |
| 536 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=35 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 537 | mc_misc | 3 make_shard_start M=36 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 538 | mc_misc | 3 shard_minus_one M=36: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.12 |
| 539 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=36 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 540 | mc_misc | 3 make_shard_start M=37 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 541 | mc_misc | 3 shard_minus_one M=37: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.11 |
| 542 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=37 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 543 | mc_misc | 3 make_shard_start M=38 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 544 | mc_misc | 3 shard_minus_one M=38: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.1 |
| 545 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=38 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 546 | mc_misc | 3 make_shard_start M=39 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 547 | mc_misc | 3 shard_minus_one M=39: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.09 |
| 548 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=39 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 549 | mc_misc | 3 make_shard_start M=40 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 550 | mc_misc | 3 shard_minus_one M=40: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.07 |
| 551 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=40 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 552 | mc_misc | 3 make_shard_start M=41 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 553 | mc_misc | 3 shard_minus_one M=41: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.09 |
| 554 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=41 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 555 | mc_misc | 3 make_shard_start M=42 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 556 | mc_misc | 3 shard_minus_one M=42: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.09 |
| 557 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=42 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 558 | mc_misc | 3 make_shard_start M=43 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 559 | mc_misc | 3 shard_minus_one M=43: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.07 |
| 560 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=43 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 561 | mc_misc | 3 make_shard_start M=44 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 562 | mc_misc | 3 shard_minus_one M=44: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.09 |
| 563 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=44 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 564 | mc_misc | 3 make_shard_start M=45 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 565 | mc_misc | 3 shard_minus_one M=45: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.09 |
| 566 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=45 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 567 | mc_misc | 3 make_shard_start M=46 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 568 | mc_misc | 3 shard_minus_one M=46: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.07 |
| 569 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=46 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.04 |
| 570 | mc_misc | 3 make_shard_start M=47 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 571 | mc_misc | 3 shard_minus_one M=47: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.09 |
| 572 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=47 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 573 | mc_misc | 3 make_shard_start M=48 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 574 | mc_misc | 3 shard_minus_one M=48: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.08 |
| 575 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=48 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 576 | mc_misc | 3 make_shard_start M=49 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 577 | mc_misc | 3 shard_minus_one M=49: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.08 |
| 578 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=49 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.04 |
| 579 | mc_misc | 3 make_shard_start M=50 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 580 | mc_misc | 3 shard_minus_one M=50: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.07 |
| 581 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=50 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 582 | mc_misc | 3 make_shard_start M=51 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.01 |
| 583 | mc_misc | 3 shard_minus_one M=51: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.07 |
| 584 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=51 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.04 |
| 585 | mc_misc | 3 make_shard_start M=52 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 586 | mc_misc | 3 shard_minus_one M=52: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.07 |
| 587 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=52 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 588 | mc_misc | 3 make_shard_start M=53 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.01 |
| 589 | mc_misc | 3 shard_minus_one M=53: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.07 |
| 590 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=53 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.04 |
| 591 | mc_misc | 3 make_shard_start M=54 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 592 | mc_misc | 3 shard_minus_one M=54: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.06 |
| 593 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=54 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.04 |
| 594 | mc_misc | 3 make_shard_start M=55 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 595 | mc_misc | 3 shard_minus_one M=55: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.09 |
| 596 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=55 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 597 | mc_misc | 3 make_shard_start M=56 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 598 | mc_misc | 3 shard_minus_one M=56: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.09 |
| 599 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=56 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 600 | mc_misc | 3 make_shard_start M=57 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.01 |
| 601 | mc_misc | 3 shard_minus_one M=57: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.08 |
| 602 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=57 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 603 | mc_misc | 3 make_shard_start M=58 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 604 | mc_misc | 3 shard_minus_one M=58: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.08 |
| 605 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=58 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 606 | mc_misc | 3 make_shard_start M=59 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.01 |
| 607 | mc_misc | 3 shard_minus_one M=59: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.05 |
| 608 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=59 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.04 |
| 609 | mc_misc | 3 make_shard_start M=60 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 610 | mc_misc | 3 shard_minus_one M=60: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.08 |
| 611 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=60 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.04 |
| 612 | mc_misc | 3 make_shard_start M=61 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.02 |
| 613 | mc_misc | 3 shard_minus_one M=61: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.08 |
| 614 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=61 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.04 |
| 615 | mc_misc | 3 make_shard_start M=62 == base + h 2^M | base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10 | records; read_start cu:315 | PROVED | PROVED | 0.01 |
| 616 | mc_misc | 3 shard_minus_one M=62: base-1, number-1 exact | base >= 1, number >= 1 | search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1 | PROVED | PROVED | 0.07 |
| 617 | mc_misc | 3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M=62 | as make_shard_start, base >= 1 | L307 limit.descent | PROVED | PROVED | 0.03 |
| 618 | mc_misc | 3 add_shifted<23> M=22 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.08 |
| 619 | mc_misc | 3 add_shifted<20> M=22 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.19 |
| 620 | mc_misc | 3 add_shifted<24> M=23 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.07 |
| 621 | mc_misc | 3 add_shifted<21> M=23 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.59 |
| 622 | mc_misc | 3 add_shifted<25> M=24 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.08 |
| 623 | mc_misc | 3 add_shifted<22> M=24 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.18 |
| 624 | mc_misc | 3 add_shifted<26> M=25 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.06 |
| 625 | mc_misc | 3 add_shifted<23> M=25 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.22 |
| 626 | mc_misc | 3 add_shifted<27> M=26 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.11 |
| 627 | mc_misc | 3 add_shifted<24> M=26 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.3 |
| 628 | mc_misc | 3 add_shifted<28> M=27 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.03 |
| 629 | mc_misc | 3 add_shifted<25> M=27 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.41 |
| 630 | mc_misc | 3 add_shifted<29> M=28 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.03 |
| 631 | mc_misc | 3 add_shifted<26> M=28 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.26 |
| 632 | mc_misc | 3 add_shifted<30> M=29 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.05 |
| 633 | mc_misc | 3 add_shifted<27> M=29 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.72 |
| 634 | mc_misc | 3 add_shifted<31> M=30 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.04 |
| 635 | mc_misc | 3 add_shifted<28> M=30 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.23 |
| 636 | mc_misc | 3 add_shifted<32> M=31 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.03 |
| 637 | mc_misc | 3 add_shifted<29> M=31 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.31 |
| 638 | mc_misc | 3 add_shifted<33> M=32 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.07 |
| 639 | mc_misc | 3 add_shifted<30> M=32 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.16 |
| 640 | mc_misc | 3 add_shifted<34> M=33 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.11 |
| 641 | mc_misc | 3 add_shifted<31> M=33 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.3 |
| 642 | mc_misc | 3 add_shifted<35> M=34 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.08 |
| 643 | mc_misc | 3 add_shifted<32> M=34 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.25 |
| 644 | mc_misc | 3 add_shifted<36> M=35 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.04 |
| 645 | mc_misc | 3 add_shifted<33> M=35 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.98 |
| 646 | mc_misc | 3 add_shifted<37> M=36 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.09 |
| 647 | mc_misc | 3 add_shifted<34> M=36 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.76 |
| 648 | mc_misc | 3 add_shifted<38> M=37 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.06 |
| 649 | mc_misc | 3 add_shifted<35> M=37 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 1.72 |
| 650 | mc_misc | 3 add_shifted<39> M=38 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.05 |
| 651 | mc_misc | 3 add_shifted<36> M=38 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 1.18 |
| 652 | mc_misc | 3 add_shifted<40> M=39 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.06 |
| 653 | mc_misc | 3 add_shifted<37> M=39 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 1.63 |
| 654 | mc_misc | 3 add_shifted<41> M=40 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.07 |
| 655 | mc_misc | 3 add_shifted<38> M=40 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 1.65 |
| 656 | mc_misc | 3 add_shifted<42> M=41 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.09 |
| 657 | mc_misc | 3 add_shifted<39> M=41 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 1.09 |
| 658 | mc_misc | 3 add_shifted<43> M=42 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.08 |
| 659 | mc_misc | 3 add_shifted<40> M=42 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 2.09 |
| 660 | mc_misc | 3 add_shifted<44> M=43 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.06 |
| 661 | mc_misc | 3 add_shifted<41> M=43 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.99 |
| 662 | mc_misc | 3 add_shifted<45> M=44 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.15 |
| 663 | mc_misc | 3 add_shifted<42> M=44 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 1.56 |
| 664 | mc_misc | 3 add_shifted<46> M=45 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.05 |
| 665 | mc_misc | 3 add_shifted<43> M=45 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 1.93 |
| 666 | mc_misc | 3 add_shifted<47> M=46 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.07 |
| 667 | mc_misc | 3 add_shifted<44> M=46 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 1.66 |
| 668 | mc_misc | 3 add_shifted<48> M=47 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.09 |
| 669 | mc_misc | 3 add_shifted<45> M=47 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.77 |
| 670 | mc_misc | 3 add_shifted<49> M=48 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.05 |
| 671 | mc_misc | 3 add_shifted<46> M=48 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 2.23 |
| 672 | mc_misc | 3 add_shifted<50> M=49 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.14 |
| 673 | mc_misc | 3 add_shifted<47> M=49 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 1.62 |
| 674 | mc_misc | 3 add_shifted<51> M=50 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.1 |
| 675 | mc_misc | 3 add_shifted<48> M=50 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 1.18 |
| 676 | mc_misc | 3 add_shifted<52> M=51 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.08 |
| 677 | mc_misc | 3 add_shifted<49> M=51 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 1.65 |
| 678 | mc_misc | 3 add_shifted<53> M=52 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.07 |
| 679 | mc_misc | 3 add_shifted<50> M=52 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 2.17 |
| 680 | mc_misc | 3 add_shifted<54> M=53 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.12 |
| 681 | mc_misc | 3 add_shifted<51> M=53 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 1.54 |
| 682 | mc_misc | 3 add_shifted<55> M=54 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.12 |
| 683 | mc_misc | 3 add_shifted<52> M=54 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 1.41 |
| 684 | mc_misc | 3 add_shifted<56> M=55 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.07 |
| 685 | mc_misc | 3 add_shifted<53> M=55 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 1.67 |
| 686 | mc_misc | 3 add_shifted<57> M=56 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.22 |
| 687 | mc_misc | 3 add_shifted<54> M=56 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 1.76 |
| 688 | mc_misc | 3 add_shifted<58> M=57 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.13 |
| 689 | mc_misc | 3 add_shifted<55> M=57 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 2.66 |
| 690 | mc_misc | 3 add_shifted<59> M=58 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.15 |
| 691 | mc_misc | 3 add_shifted<56> M=58 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 1.96 |
| 692 | mc_misc | 3 add_shifted<60> M=59 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.07 |
| 693 | mc_misc | 3 add_shifted<57> M=59 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 1.74 |
| 694 | mc_misc | 3 add_shifted<61> M=60 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.09 |
| 695 | mc_misc | 3 add_shifted<58> M=60 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.96 |
| 696 | mc_misc | 3 add_shifted<62> M=61 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.1 |
| 697 | mc_misc | 3 add_shifted<59> M=61 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 1.77 |
| 698 | mc_misc | 3 add_shifted<63> M=62 (oee: 2s+1) == base + v 2^SHIFT == oee: 2s+1 | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.05 |
| 699 | mc_misc | 3 add_shifted<60> M=62 (j2: 9 floor(s/4)) == base + v 2^SHIFT == j2: 9 floor(s/4) | 1 <= base < 2^M, high < 2^28 | read_start cu:314-315 (high < 2^28); records (base < 2^M) | PROVED | PROVED | 0.72 |
| 700 | mc_misc | 3 seed_shard_trajectory f=0: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.07 |
| 701 | mc_misc | 3 seed_shard_trajectory f=1: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.15 |
| 702 | mc_misc | 3 seed_shard_trajectory f=2: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.11 |
| 703 | mc_misc | 3 seed_shard_trajectory f=3: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.16 |
| 704 | mc_misc | 3 seed_shard_trajectory f=4: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.1 |
| 705 | mc_misc | 3 seed_shard_trajectory f=5: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.11 |
| 706 | mc_misc | 3 seed_shard_trajectory f=6: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.08 |
| 707 | mc_misc | 3 seed_shard_trajectory f=7: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.16 |
| 708 | mc_misc | 3 seed_shard_trajectory f=8: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.08 |
| 709 | mc_misc | 3 seed_shard_trajectory f=9: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.11 |
| 710 | mc_misc | 3 seed_shard_trajectory f=10: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.18 |
| 711 | mc_misc | 3 seed_shard_trajectory f=11: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.14 |
| 712 | mc_misc | 3 seed_shard_trajectory f=12: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.15 |
| 713 | mc_misc | 3 seed_shard_trajectory f=13: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.45 |
| 714 | mc_misc | 3 seed_shard_trajectory f=14: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.13 |
| 715 | mc_misc | 3 seed_shard_trajectory f=15: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.18 |
| 716 | mc_misc | 3 seed_shard_trajectory f=16: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.14 |
| 717 | mc_misc | 3 seed_shard_trajectory f=17: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.16 |
| 718 | mc_misc | 3 seed_shard_trajectory f=18: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.19 |
| 719 | mc_misc | 3 seed_shard_trajectory f=19: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.15 |
| 720 | mc_misc | 3 seed_shard_trajectory f=20: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.11 |
| 721 | mc_misc | 3 seed_shard_trajectory f=21: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.47 |
| 722 | mc_misc | 3 seed_shard_trajectory f=22: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.13 |
| 723 | mc_misc | 3 seed_shard_trajectory f=23: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.23 |
| 724 | mc_misc | 3 seed_shard_trajectory f=24: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.32 |
| 725 | mc_misc | 3 seed_shard_trajectory f=25: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.12 |
| 726 | mc_misc | 3 seed_shard_trajectory f=26: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.36 |
| 727 | mc_misc | 3 seed_shard_trajectory f=27: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.17 |
| 728 | mc_misc | 3 seed_shard_trajectory f=28: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.14 |
| 729 | mc_misc | 3 seed_shard_trajectory f=29: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.14 |
| 730 | mc_misc | 3 seed_shard_trajectory f=30: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.17 |
| 731 | mc_misc | 3 seed_shard_trajectory f=31: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.18 |
| 732 | mc_misc | 3 seed_shard_trajectory f=32: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.31 |
| 733 | mc_misc | 3 seed_shard_trajectory f=33: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.33 |
| 734 | mc_misc | 3 seed_shard_trajectory f=34: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.22 |
| 735 | mc_misc | 3 seed_shard_trajectory f=35: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.12 |
| 736 | mc_misc | 3 seed_shard_trajectory f=36: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.33 |
| 737 | mc_misc | 3 seed_shard_trajectory f=37: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.16 |
| 738 | mc_misc | 3 seed_shard_trajectory f=38: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.09 |
| 739 | mc_misc | 3 seed_shard_trajectory f=39: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.25 |
| 740 | mc_misc | 3 seed_shard_trajectory f=40: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.23 |
| 741 | mc_misc | 3 seed_shard_trajectory f=41: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.08 |
| 742 | mc_misc | 3 seed_shard_trajectory f=42: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.42 |
| 743 | mc_misc | 3 seed_shard_trajectory f=43: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.1 |
| 744 | mc_misc | 3 seed_shard_trajectory f=44: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.19 |
| 745 | mc_misc | 3 seed_shard_trajectory f=45: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.42 |
| 746 | mc_misc | 3 seed_shard_trajectory f=46: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.48 |
| 747 | mc_misc | 3 seed_shard_trajectory f=47: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.18 |
| 748 | mc_misc | 3 seed_shard_trajectory f=48: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.15 |
| 749 | mc_misc | 3 seed_shard_trajectory f=49: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.19 |
| 750 | mc_misc | 3 seed_shard_trajectory f=50: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.09 |
| 751 | mc_misc | 3 seed_shard_trajectory f=51: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.36 |
| 752 | mc_misc | 3 seed_shard_trajectory f=52: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.18 |
| 753 | mc_misc | 3 seed_shard_trajectory f=53: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.36 |
| 754 | mc_misc | 3 seed_shard_trajectory f=54: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.18 |
| 755 | mc_misc | 3 seed_shard_trajectory f=55: == (a + SHARD_HIGH) 3^f + p | a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f | read_start cu:314-315; f = offset+g <= 55 | PROVED | PROVED | 0.13 |
| 756 | mc_bounds | 4 START_MAX_BITS claim: step-3 entry values < 2^(86+36) = 2^122. Exact bound: n < 2^111.173 (M=62) | read_start accepted S, GPU groups f <= THREEPOWEROFFSET+15 | cu:314-315, cu:332, shard72_gpu.cuh L4 | PROVED | PROVED | 0.0 |
| 757 | mc_bounds | 4 T^K(r) <= 3^f - 1 (r < 2^K), induction step on y = x+1 <= 2E (= 3^f 2^(K-i), K-i >= 1) | y >= 1 | - | PROVED | PROVED | 0.0 |
| 758 | mc_bounds | 4 CUTOFFPOWER <= 123 argument: pair<true> is exact for n + 1 <= floor(2^136/3^8) = 2^123.3203; callers give n + 1 <= 2^C (C <= 123) or seed n < 2^111.17 |  |  | PROVED | PROVED | 0.0 |
| 759 | mc_bounds | 4 shard_checkpoint comment: (3/2)^16 = 656.84 <= 657 and 657 < 2^10 |  |  | PROVED | PROVED | 0.0 |
| 760 | mc_bounds | 4 JUMP_GUARD comment: (3/2)^17 = 2^9.9444 < 2^9.95 |  |  | PROVED | PROVED | 0.0 |
| 761 | mc_bounds | 4 jump_narrow_bits comment: 3^K (2^(G-K) + 1) <= 2^96 for K = 1..15 (G = 96 + K - width(3^K)) |  |  | PROVED | PROVED | 0.0 |
| 762 | mc_bounds | 4 shard72_gpu.cuh L3-4: THREEPOWEROFFSET(62) = 40, 3^55 = 2^87.173 < 2^88 |  |  | PROVED | PROVED | 0.0 |
| 763 | mc_checker | 5 step: returns false <=> (x odd and 3x+1 >= 2^128) | all u128 x | - | PROVED | PROVED | 0.0 |
| 764 | mc_checker | 5 step: returns true => x' == T(x) exactly | all u128 x | - | PROVED | PROVED | 0.01 |
| 765 | mc_checker | 5 ctz128(x) == trailing zeros, x != 0 | x != 0 | steps() L100 returns before x == 0; merge_oee: x odd | PROVED | PROVED | 0.06 |
| 766 | mc_checker | 5 ctz128(0) (informative: returns 63, not 128)<br>cex: ctz128(0)=0x3f | x == 0 | - | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.0 |
| 767 | mc_checker | 5 trailing_ones(x) == trailing ones, x != 2^128-1 | x != 2^128 - 1 | merge_oee: x = 2^128-1 fails step() in the first loop iteration (x > 0x55..54) | PROVED | PROVED | 0.06 |
| 768 | mc_checker | 5 mod_const<3>(x) == x mod 3 | all u128 x | - | PROVED | PROVED | 0.06 |
| 769 | mc_checker | 5 mod_const<9>(x) == x mod 9 | all u128 x | - | PROVED | PROVED | 0.08 |
| 770 | mc_checker | 5 mod_const<81>(x) == x mod 81 | all u128 x | - | PROVED | PROVED | 0.23 |
| 771 | mc_checker | 5 inverse(3) (7 Newton steps, host) * 3 == 1 mod 2^128 [inv = 0xaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaab] | d = 3, 9, 81 | Context::init L402 | PROVED | PROVED | 0.0 |
| 772 | mc_checker | 5 inverse(9) (7 Newton steps, host) * 9 == 1 mod 2^128 [inv = 0x38e38e38e38e38e38e38e38e38e38e39] | d = 3, 9, 81 | Context::init L402 | PROVED | PROVED | 0.0 |
| 773 | mc_checker | 5 inverse(81) (7 Newton steps, host) * 81 == 1 mod 2^128 [inv = 0x948b0fcd6e9e06522c3f35ba781948b1] | d = 3, 9, 81 | Context::init L402 | PROVED | PROVED | 0.0 |
| 774 | mc_checker | 5 Newton lemma: dx = 1 + 8t => dx(2-dx) - 1 = -(K t)^2 divisible by K^2 (K=8) | any integer t | - | PROVED | PROVED | 0.17 |
| 775 | mc_checker | 5 Newton lemma: dx = 1 + 64t => dx(2-dx) - 1 = -(K t)^2 divisible by K^2 (K=64) | any integer t | - | PROVED | PROVED | 0.56 |
| 776 | mc_checker | 5 Newton lemma: dx = 1 + 4096t => dx(2-dx) - 1 = -(K t)^2 divisible by K^2 (K=4096) | any integer t | - | PROVED | PROVED | 1.26 |
| 777 | mc_checker | 5 Newton lemma: dx = 1 + 16777216t => dx(2-dx) - 1 = -(K t)^2 divisible by K^2 (K=16777216) | any integer t | - | PROVED | PROVED | 0.05 |
| 778 | mc_checker | 5 Newton lemma: dx = 1 + 281474976710656t => dx(2-dx) - 1 = -(K t)^2 divisible by K^2 (K=281474976710656) | any integer t | - | PROVED | PROVED | 0.0 |
| 779 | mc_checker | 5 Newton lemma: dx = 1 + 79228162514264337593543950336t => dx(2-dx) - 1 = -(K t)^2 divisible by K^2 (K=79228162514264337593543950336) | any integer t | - | PROVED | PROVED | 0.0 |
| 780 | mc_checker | 5 far_bound: no wrap, far == max(2n+1, ceil(9(n+1)/4) - 1) | 1 <= n <= (2^128-4)/9 - 1 | starts n < 2^86 (cu:314) | PROVED | PROVED | 0.03 |
| 781 | mc_checker | 5 far_bound wraps just above the domain (informative)<br>cex: n=0x1c71c71c71c71c71c71c71c71c71c71c, b=0x1 | n = (2^128-4)/9 | - | COUNTEREXAMPLE | COUNTEREXAMPLE | 0.0 |
| 782 | mc_checker | 5 far_bound: x >= far(n) => merge_pm, merge_j2, merge_oee all false (skip loses nothing) | 1 <= n <= (2^128-4)/9 - 1, all u128 x | - | PROVED | PROVED | 3.0 |
| 783 | mc_checker | 5 far_bound: x >= far => 2x-1 >= 3n, x-1 >= 2n, 4(x+1) >= 9(n+1) | as above | - | PROVED | PROVED | 0.02 |
| 784 | mc_checker | 5 preimage_ok branch 0 (back=1) true => 1 <= m < n and T^1(m) == n | all u128 n | - | PROVED | PROVED | 0.1 |
| 785 | mc_checker | 5 preimage_ok branch 1 (back=3) true => 1 <= m < n and T^3(m) == n | all u128 n | - | PROVED | PROVED | 17.92 |
| 786 | mc_checker | 5 preimage_ok branch 2 (back=6) true => 1 <= m < n and T^6(m) == n | all u128 n | - | PROVED | PROVED | 46.91 |
| 787 | mc_checker | 5 preimage_ok accepts every n = 2 mod 3, 3 < n < 2^120 (completeness) | n = 2 mod 3 | - | PROVED | PROVED | 393.81 |
| 788 | mc_checker | 5 preimage_ok accepts every n = 4 mod 9, 9 < n < 2^120 (completeness) | n = 4 mod 9 | - | **TIMEOUT** (expected PROVED) | PROVED | 600.01 |
| 789 | mc_checker | 5 preimage_ok accepts every n = 10 mod 81, 81 < n < 2^120 (completeness) | n = 10 mod 81 | - | **TIMEOUT** (expected PROVED) | PROVED | 600.06 |
| 790 | mc_checker | 5 merge_pm true => 1 <= y < n and T(y) == x | all u128 x, n | - | PROVED | PROVED | 0.16 |
| 791 | mc_checker | 5 merge_j2 true => 1 <= n1 < n and T^2(n1) == x | all u128 x, n | - | PROVED | PROVED | 0.3 |
| 792 | mc_checker | 5 merge_oee true (l=1) => 1 <= m < n and T^(l+1)(m) == T^(l+2)(x) | trailing ones(x) = 1 | - | PROVED | PROVED | 0.24 |
| 793 | mc_checker | 5 merge_oee true (l=2) => 1 <= m < n and T^(l+1)(m) == T^(l+2)(x) | trailing ones(x) = 2 | - | PROVED | PROVED | 1.41 |
| 794 | mc_checker | 5 merge_oee true (l=3) => 1 <= m < n and T^(l+1)(m) == T^(l+2)(x) | trailing ones(x) = 3 | - | PROVED | PROVED | 8.26 |
| 795 | mc_checker | 5 merge_oee true (l=4) => 1 <= m < n and T^(l+1)(m) == T^(l+2)(x) | trailing ones(x) = 4 | - | PROVED | PROVED | 21.26 |
| 796 | mc_checker | 5 merge_oee true (l=5) => 1 <= m < n and T^(l+1)(m) == T^(l+2)(x) | trailing ones(x) = 5 | - | PROVED | PROVED | 28.47 |
| 797 | mc_checker | 5 merge_oee true (l=6) => 1 <= m < n and T^(l+1)(m) == T^(l+2)(x) | trailing ones(x) = 6 | - | PROVED | PROVED | 31.79 |
| 798 | mc_checker | 5 merge_oee true (l=7) => 1 <= m < n and T^(l+1)(m) == T^(l+2)(x) | trailing ones(x) = 7 | - | PROVED | PROVED | 54.56 |
| 799 | mc_checker | 5 merge_oee true (l=8) => 1 <= m < n and T^(l+1)(m) == T^(l+2)(x) | trailing ones(x) = 8 | - | PROVED | PROVED | 55.33 |
| 800 | mc_checker | 5 merge_oee true (l=9) => 1 <= m < n and T^(l+1)(m) == T^(l+2)(x) | trailing ones(x) = 9 | - | PROVED | PROVED | 87.06 |
| 801 | mc_checker | 5 merge_oee true (l=10) => 1 <= m < n and T^(l+1)(m) == T^(l+2)(x) | trailing ones(x) = 10 | - | PROVED | PROVED | 104.47 |
| 802 | mc_checker | 5 merge_oee true (l=11) => 1 <= m < n and T^(l+1)(m) == T^(l+2)(x) | trailing ones(x) = 11 | - | PROVED | PROVED | 66.13 |
| 803 | mc_checker | 5 merge_oee prefix: x odd, x >= 3, m = x>>1 < n => 1 <= m = (x-1)/2 < n | all | - | PROVED | PROVED | 0.01 |
| 804 | mc_lemmas | 6a x even => (x/2) mod 9 == 5*(x mod 9) mod 9 | x >= 0 integer (all 128-bit x) | - | PROVED | PROVED | 0.0 |
| 805 | mc_lemmas | 6a x odd => ((3x+1)/2) mod 9 == 5*(3*(x mod 9)+1) mod 9 | x >= 0 odd integer (any 3x+1, so in particular 3x+1 < 2^128) | - | PROVED | PROVED | 0.0 |
| 806 | mc_lemmas | 6a x even => (x/2) mod 81 == 41*(x mod 81) mod 81 | x >= 0 integer (all 128-bit x) | - | PROVED | PROVED | 0.0 |
| 807 | mc_lemmas | 6a x odd => ((3x+1)/2) mod 81 == 41*(3*(x mod 81)+1) mod 81 | x >= 0 odd integer (any 3x+1, so in particular 3x+1 < 2^128) | - | PROVED | PROVED | 0.0 |
| 808 | mc_lemmas | 6c pm: x = 2 mod 3 => ((2x-1)/3 < n <=> x <= floor(3n/2)) | x = 2 mod 3, n >= 1 | - | PROVED | PROVED | 0.0 |
| 809 | mc_lemmas | 6c j2: x = 8 mod 9 => (4(x+1)/9 - 1 < n <=> x + 1 <= 9 floor(n/4)) | x = 8 mod 9 | - | PROVED | PROVED | 0.0 |
| 810 | mc_lemmas | 6c j2 (no residue): 4(x+1) < 9(n+1) <=> x < ceil(9(n+1)/4) - 1 | x >= 0 | - | PROVED | PROVED | 0.0 |
| 811 | mc_lemmas | 6c oee: x odd => ((x-1)/2 < n <=> x < 2n + 1) | x odd | - | PROVED | PROVED | 0.0 |
| 812 | mc_lemmas | 6c merge_pm(x, n) true => x <= floor(3n/2) | all u128 | - | PROVED | PROVED | 0.02 |
| 813 | mc_lemmas | 6c merge_j2(x, n) true => x + 1 <= 9 floor(n/4) | all u128 | - | PROVED | PROVED | 0.29 |
| 814 | mc_lemmas | 6c merge_oee(x, n) true => x < 2n + 1 | all u128 | - | PROVED | PROVED | 0.0 |
| 815 | mc_lemmas | 6c tight far bound: x >= max(2n+1, 9 floor(n/4)) => no merge (far_bound's b = ceil(9(n+1)/4)-1 >= 9 floor(n/4)) | all u128 | - | PROVED | PROVED | 10.25 |
| 816 | mc_lemmas | 6b closed form, induction step: T(2u - 1) == 3u - 1 (u >= 1) | u >= 1 | - | PROVED | PROVED | 0.0 |
| 817 | mc_lemmas | 6b 3^l mod 4: t = 1 mod 4 => 3t = 3 mod 4, t = 3 mod 4 => 3t = 1 mod 4 | t >= 1 | - | PROVED | PROVED | 0.0 |
| 818 | mc_lemmas | 6b l even: 3^l y - 1 = 0 mod 4 <=> y = 1 mod 4 | y >= 1, w4 = j y any | - | PROVED | PROVED | 0.01 |
| 819 | mc_lemmas | 6b l odd: 3^l y - 1 = 0 mod 4 <=> 3y = 1 mod 4 | y >= 1, w4 = j y any | - | PROVED | PROVED | 0.01 |
| 820 | mc_lemmas | 6b merge: Y odd, z = 3Y-1 = 0 mod 4 => T^2(Y-1) == T^2(3Y-1) | Y odd >= 1 | - | PROVED | PROVED | 0.01 |
| 821 | mc_lemmas | 6b unrolled l=1: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 822 | mc_lemmas | 6b unrolled l=2: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 823 | mc_lemmas | 6b unrolled l=3: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 824 | mc_lemmas | 6b unrolled l=4: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 825 | mc_lemmas | 6b unrolled l=5: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 826 | mc_lemmas | 6b unrolled l=6: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 827 | mc_lemmas | 6b unrolled l=7: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 828 | mc_lemmas | 6b unrolled l=8: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 829 | mc_lemmas | 6b unrolled l=9: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 830 | mc_lemmas | 6b unrolled l=10: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 831 | mc_lemmas | 6b unrolled l=11: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 832 | mc_lemmas | 6b unrolled l=12: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 833 | mc_lemmas | 6b unrolled l=13: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 834 | mc_lemmas | 6b unrolled l=14: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 835 | mc_lemmas | 6b unrolled l=15: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 836 | mc_lemmas | 6b unrolled l=16: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 837 | mc_lemmas | 6b unrolled l=17: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 838 | mc_lemmas | 6b unrolled l=18: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 839 | mc_lemmas | 6b unrolled l=19: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 840 | mc_lemmas | 6b unrolled l=20: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 841 | mc_lemmas | 6b unrolled l=21: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 842 | mc_lemmas | 6b unrolled l=22: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 843 | mc_lemmas | 6b unrolled l=23: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 844 | mc_lemmas | 6b unrolled l=24: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.01 |
| 845 | mc_lemmas | 6b unrolled l=25: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.01 |
| 846 | mc_lemmas | 6b unrolled l=26: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 847 | mc_lemmas | 6b unrolled l=27: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 848 | mc_lemmas | 6b unrolled l=28: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 849 | mc_lemmas | 6b unrolled l=29: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 850 | mc_lemmas | 6b unrolled l=30: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 851 | mc_lemmas | 6b unrolled l=31: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 852 | mc_lemmas | 6b unrolled l=32: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.01 |
| 853 | mc_lemmas | 6b unrolled l=33: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 854 | mc_lemmas | 6b unrolled l=34: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 855 | mc_lemmas | 6b unrolled l=35: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 856 | mc_lemmas | 6b unrolled l=36: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 857 | mc_lemmas | 6b unrolled l=37: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 858 | mc_lemmas | 6b unrolled l=38: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 859 | mc_lemmas | 6b unrolled l=39: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 860 | mc_lemmas | 6b unrolled l=40: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 861 | mc_lemmas | 6b unrolled l=41: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 862 | mc_lemmas | 6b unrolled l=42: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 863 | mc_lemmas | 6b unrolled l=43: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 864 | mc_lemmas | 6b unrolled l=44: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 865 | mc_lemmas | 6b unrolled l=45: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 866 | mc_lemmas | 6b unrolled l=46: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 867 | mc_lemmas | 6b unrolled l=47: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.01 |
| 868 | mc_lemmas | 6b unrolled l=48: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 869 | mc_lemmas | 6b unrolled l=49: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 870 | mc_lemmas | 6b unrolled l=50: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 871 | mc_lemmas | 6b unrolled l=51: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.01 |
| 872 | mc_lemmas | 6b unrolled l=52: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.0 |
| 873 | mc_lemmas | 6b unrolled l=53: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.01 |
| 874 | mc_lemmas | 6b unrolled l=54: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.01 |
| 875 | mc_lemmas | 6b unrolled l=55: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.01 |
| 876 | mc_lemmas | 6b unrolled l=56: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.01 |
| 877 | mc_lemmas | 6b unrolled l=57: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.01 |
| 878 | mc_lemmas | 6b unrolled l=58: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.01 |
| 879 | mc_lemmas | 6b unrolled l=59: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.01 |
| 880 | mc_lemmas | 6b unrolled l=60: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.01 |
| 881 | mc_lemmas | 6b unrolled l=61: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.01 |
| 882 | mc_lemmas | 6b unrolled l=62: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.01 |
| 883 | mc_lemmas | 6b unrolled l=63: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.01 |
| 884 | mc_lemmas | 6b unrolled l=64: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded | y odd | - | PROVED | PROVED | 0.01 |
| 885 | mc_lemmas | 6b OEE closed form, mod-4 test and T^(l+1)(m) == T^(l+2)(x): every odd 3 <= x < 2^22 | odd 3 <= x < 2^22 | exhaustive | PROVED | PROVED | 5.07 |
