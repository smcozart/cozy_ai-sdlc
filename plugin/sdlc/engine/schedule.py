"""R8 schedule: what's ready, what blocks what, and blocked_by cycles."""
from board import cycles, done


def run(fx, board):
    landed = done(fx)
    return {'ready': sorted(int(n) for n, s in board.items() if s == 'ready'),
            'blocked': {str(i['number']): sorted(set(i.get('blocked_by') or []) - landed)
                        for i in fx.issues if board[str(i['number'])] in ('blocked', 'stuck')},
            'cycles': [list(c) for c in cycles(fx)]}
