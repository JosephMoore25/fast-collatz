package lease

import (
	"context"
	"errors"
	"math/big"
	"regexp"
	"slices"
	"strings"
)

var (
	decimal  = regexp.MustCompile(`^(0|[1-9][0-9]{0,25})$`)
	hexHash  = regexp.MustCompile(`^[0-9a-fA-F]{8}$`)
	hexStart = regexp.MustCompile(`^[0-9a-fA-F]{1,24}$`)
)

type Run struct {
	ID    string `json:"run_id"`
	Start string `json:"start"`
	End   string `json:"end"`
	Bits  int    `json:"bits"`
	Rules string `json:"rules"`
}

// A lease is one complete CUDA window. See read_start in cuda/collatz_cudav7.cu.
type interval struct {
	Run
	start, width *big.Int
	count        int64
}

func newInterval(run Run) (interval, error) {
	if strings.TrimSpace(run.ID) == "" || len(run.ID) > 128 ||
		strings.TrimSpace(run.Rules) == "" || len(run.Rules) > 128 {
		return interval{}, errors.New("run ID and CUDA rules are required (maximum 128 bytes each)")
	}
	if run.Bits < 12 || run.Bits > 72 {
		return interval{}, errors.New("bits must be between 12 and 72")
	}
	if !decimal.MatchString(run.Start) || !decimal.MatchString(run.End) {
		return interval{}, errors.New("start and end must be canonical unsigned decimal integers")
	}
	start, _ := new(big.Int).SetString(run.Start, 10)
	end, _ := new(big.Int).SetString(run.End, 10)
	width := new(big.Int).Lsh(big.NewInt(1), uint(run.Bits))
	alignment := new(big.Int).Rsh(new(big.Int).Set(width), 10)
	if new(big.Int).Mod(start, alignment).Sign() != 0 {
		return interval{}, errors.New("start must be a multiple of 2^(bits-10)")
	}
	span := new(big.Int).Sub(end, start)
	var remainder big.Int
	count, _ := new(big.Int).QuoRem(span, width, &remainder)
	if count.Sign() <= 0 || remainder.Sign() != 0 {
		return interval{}, errors.New("end must be above start and the interval must contain whole leases")
	}
	if end.Cmp(new(big.Int).Lsh(big.NewInt(1), 86)) >= 0 ||
		end.Cmp(new(big.Int).Lsh(big.NewInt(1), uint(run.Bits+18))) >= 0 {
		return interval{}, errors.New("end must be below 2^86 and 2^(bits+18)")
	}
	return interval{Run: run, start: start, width: width, count: count.Int64()}, nil
}

func (r interval) endpoint(ordinal int64) *big.Int {
	return new(big.Int).Add(r.start, new(big.Int).Mul(r.width, big.NewInt(ordinal)))
}

type Result struct {
	Hash    string   `json:"hash"`
	Cutoffs []string `json:"cutoffs"`
}

// Normalize numerically so spelling and ordering do not affect acknowledgement retries.
func normalize(result Result) (Result, []*big.Int, error) {
	if !hexHash.MatchString(result.Hash) || result.Cutoffs == nil {
		return Result{}, nil, errors.New("result requires an eight-digit hex hash and a cutoff array")
	}
	if len(result.Cutoffs) > 65536 {
		return Result{}, nil, errors.New("too many cutoff starts")
	}
	starts := make([]*big.Int, 0, len(result.Cutoffs))
	for _, text := range result.Cutoffs {
		if !hexStart.MatchString(text) {
			return Result{}, nil, errors.New("invalid cutoff start")
		}
		start, _ := new(big.Int).SetString(text, 16)
		starts = append(starts, start)
	}
	slices.SortFunc(starts, (*big.Int).Cmp)
	starts = slices.CompactFunc(starts, func(a, b *big.Int) bool { return a.Cmp(b) == 0 })
	canonical := Result{Hash: strings.ToUpper(result.Hash), Cutoffs: make([]string, 0, len(starts))}
	for _, start := range starts {
		canonical.Cutoffs = append(canonical.Cutoffs, start.Text(16))
	}
	return canonical, starts, nil
}

func (r interval) verifyCutoffs(ctx context.Context, ordinal int64, starts []*big.Int) error {
	lower, upper := r.endpoint(ordinal), r.endpoint(ordinal+1)
	one, three := big.NewInt(1), big.NewInt(3)
	for _, start := range starts {
		if start.Sign() <= 0 || start.Cmp(lower) < 0 || start.Cmp(upper) >= 0 {
			return errors.New("cutoff start is outside the lease")
		}
		n := new(big.Int).Set(start)
		for step := 0; n.Cmp(one) != 0 && n.Cmp(start) >= 0; step++ {
			if step == 1_000_000 {
				return errors.New("exact cutoff replay did not resolve")
			}
			if step%1024 == 0 {
				if err := ctx.Err(); err != nil {
					return err
				}
			}
			if n.Bit(0) == 1 {
				n.Mul(n, three).Add(n, one)
			}
			n.Rsh(n, 1)
		}
	}
	return nil
}
