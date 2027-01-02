"""Average the weights of two models of the same shape, one fine-tuned from the other.

The fine-tuned model hears real recordings better in some hymns and worse in others;
halfway between it and the model it started from does better than either (RESULTS.md).

    python average_weights.py runs/v3/best.weights.h5 runs/ft_-1/last.weights.h5 --out models/begena_nmp_v3.weights.h5
"""
import argparse

from bp_common import build_model

ap = argparse.ArgumentParser()
ap.add_argument("weights", nargs="+")
ap.add_argument("--out", required=True)
a = ap.parse_args()
model = build_model(True)
sets = []
for w in a.weights:
    model.load_weights(w)
    sets.append(model.get_weights())
model.set_weights([sum(ws) / len(ws) for ws in zip(*sets)])
model.save_weights(a.out)
print("wrote", a.out)
