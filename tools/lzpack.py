"""Shared LZSS format with 16-bit distances, used by the native REU loaders."""
def compress(source: bytes, window: int = 8192, min_match: int = 3, lazy: bool = False) -> bytes:
    out=bytearray(); literals=bytearray(); pos=0
    def flush():
        while literals:
            count=min(128,len(literals)); out.append(count-1)
            out.extend(literals[:count]); del literals[:count]
    def match(at):
        best_len=0; best_distance=0; floor=max(0,at-window)
        candidate=source.rfind(source[at:at+3],floor,at+2) if at+3<=len(source) else -1
        while candidate>=floor and candidate>=0:
            distance=at-candidate; length=0
            while length<130 and at+length<len(source) and source[at+length]==source[at+length-distance]: length+=1
            if length>best_len:
                best_len,best_distance=length,distance
                if best_len==130: break
            candidate=source.rfind(source[at:at+3],floor,candidate+2)
        return best_len,best_distance
    while pos<len(source):
        best_len,best_distance=match(pos)
        if lazy and min_match<=best_len<32 and match(pos+1)[0]>best_len+1:
            best_len=0
        if best_len>=min_match:
            flush(); out.extend((128+best_len-3,best_distance&255,(best_distance>>8)&255)); pos+=best_len
        else:
            literals.append(source[pos]); pos+=1
            if len(literals)==128: flush()
    flush(); return bytes(out)

def decompress(data: bytes, window: int = 8192) -> bytes:
    out=bytearray(); pos=0
    while pos<len(data):
        token=data[pos]; pos+=1
        if token<128:
            count=token+1; out.extend(data[pos:pos+count]); pos+=count
        else:
            distance=data[pos]+(data[pos+1]<<8); pos+=2
            if not 1<=distance<=min(len(out),window): raise ValueError('invalid LZ distance')
            for _ in range((token&127)+3): out.append(out[-distance])
    return bytes(out)


def compress_optimized(source: bytes, window: int = 65535, iterations: int = 4) -> bytes:
    """Choose a small LZ stream using iterated Huffman symbol costs.

    The on-machine format is unchanged. Each pass prices literal runs and
    each position's cached longest match; the smallest Huffman result wins.
    Greedy parses remain candidates in the callers, since joint LZ/Huffman
    optimality is not guaranteed by the price estimates.
    """
    from array import array
    from collections import Counter
    import heapq
    import itertools
    import huffpack

    if not 1 <= window <= 65535 or iterations < 1:
        raise ValueError('LZ window/iteration bounds')
    if not source:
        return b''
    size = len(source)
    lengths = bytearray(size)
    distances = array('H', [0]) * size
    for at in range(size - 2):
        floor = max(0, at - window)
        key = source[at:at + 3]
        candidate = source.rfind(key, floor, at + 2)
        best = 0
        while candidate >= floor and candidate >= 0:
            distance = at - candidate
            length = 3
            while (length < 130 and at + length < size
                   and source[at + length] == source[at + length - distance]):
                length += 1
            if length > best:
                best = length
                distances[at] = distance
                if best == 130:
                    break
            candidate = source.rfind(key, floor, candidate + 2)
        lengths[at] = best

    weights = [1] * 256
    outputs = []
    for _ in range(iterations):
        costs = array('I', [0]) * (size + 1)
        choices = array('h', [0]) * size
        prefix = array('I', [0])
        running = 0
        for byte in source:
            running += weights[byte]
            prefix.append(running)
        for at in range(size - 1, -1, -1):
            best = 2 ** 32 - 1
            choice = 0
            for count in range(1, min(128, size - at) + 1):
                cost = weights[count - 1] + prefix[at + count] - prefix[at] + costs[at + count]
                if cost < best:
                    best, choice = cost, count
            distance = distances[at]
            distance_cost = weights[distance & 255] + weights[distance >> 8]
            for count in range(3, lengths[at] + 1):
                cost = weights[125 + count] + distance_cost + costs[at + count]
                if cost < best:
                    best, choice = cost, -count
            costs[at], choices[at] = best, choice

        output = bytearray()
        at = 0
        while at < size:
            count = choices[at]
            if count > 0:
                output.append(count - 1)
                output.extend(source[at:at + count])
                at += count
            else:
                count = -count
                distance = distances[at]
                output.extend((125 + count, distance & 255, distance >> 8))
                at += count
        output = bytes(output)
        outputs.append(output)
        queue = [(count, symbol, symbol) for symbol, count in sorted(Counter(output).items())]
        heapq.heapify(queue)
        identifiers = itertools.count(256)
        while len(queue) > 1:
            left, right = heapq.heappop(queue), heapq.heappop(queue)
            heapq.heappush(queue, (left[0] + right[0], next(identifiers), (left[2], right[2])))
        weights = [16] * 256

        def visit(node, depth):
            if isinstance(node, int):
                weights[node] = max(1, depth)
            else:
                visit(node[0], depth + 1)
                visit(node[1], depth + 1)

        visit(queue[0][2], 0)
    # The LZ format also permits streams larger than Huffman's 16-bit length.
    # Prefer an encodable candidate; otherwise still return a valid LZ stream.
    return min(outputs, key=lambda stream: (len(huffpack.compress(stream))
               if len(stream) <= 65535 else 2 ** 32 + len(stream)))
