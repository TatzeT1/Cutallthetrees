class_name ChainSlots
extends RefCounted
## Feste Weltplätze der Bulldozer-Paare im Kettenzug-Finale. Die Plätze liegen auf einem festen
## Winkelraster der Rodungsfront (Teilung aus dem Radius beim Start des Finales); Paar i belegt
## jeden n-ten Platz (k ≡ i mod n) und nimmt den, der dem Spieler am nächsten ist. Ein Paar
## springt daher nur, wenn es den Spieler um etwa n/2 Plätze hinter sich gelassen hat – es
## klebt nie am Spieler. Reine Logik ohne Nodes.


## Anzahl der Plätze auf dem ganzen Kreis: Vielfaches von [param n], Platzabstand ≈
## [param spacing_m] bei Radius [param rho].
static func slot_count(rho: float, spacing_m: float, n: int) -> int:
	var per: float = TAU * maxf(rho, 1.0) / maxf(spacing_m, 1.0) / float(maxi(n, 1))
	return maxi(1, int(roundf(per))) * maxi(n, 1)


## Winkel (rad) des Platzes für Paar [param i] von [param n] bei [param slots] Plätzen, wenn
## der Spieler beim Winkel [param player_theta] steht.
static func angle(i: int, n: int, slots: int, player_theta: float) -> float:
	var step: float = TAU / float(slots)
	var c: float = player_theta / step
	var k: int = i + n * int(roundf((c - float(i)) / float(n)))
	return wrapf(float(k) * step, -PI, PI)
