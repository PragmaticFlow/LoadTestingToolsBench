import http from 'k6/http';
import { check, group } from 'k6';
import exec from 'k6/execution';
import encoding from 'k6/encoding';

// the target: set with env var BASE_URL, default http://localhost:5000.
// Several TargetApi hosts: a comma-separated list, e.g. http://10.0.0.2:5000,http://10.0.0.3:5000
const BASE_URLS = (__ENV.BASE_URL || 'http://localhost:5000')
    .split(',')
    .map((url) => url.trim().replace(/\/+$/, ''))
    .filter((url) => url.length > 0);
const USERS_PER_REQUEST = 20;
// the number of virtual users: set with env var VUS, default 300
const VUs = parseInt(__ENV.VUS || '300', 10);
// the test duration: set with env var DURATION_SEC, default 3 min
const DURATION = `${parseInt(__ENV.DURATION_SEC || '180', 10)}s`;
// random bytes in the data field of each user (sent as base64): set with env var USER_DATA_SIZE, default 0
const USER_DATA_SIZE = parseInt(__ENV.USER_DATA_SIZE || '0', 10);

export const options = {
    summaryTrendStats: ['p(50)', 'p(75)', 'p(95)', 'p(99)', 'avg', 'min', 'max'],
    // empty thresholds make k6 show these sub-metrics in the summary
    thresholds: {
        'http_req_duration{group:::post_users}': [],
        'http_req_duration{group:::get_users}': [],
    },
    scenarios: {
        // no warm-up and no ramp-up: all VUs start at once
        users_scenario: {
            executor: 'constant-vus',
            vus: VUs,
            duration: DURATION,
        },
    },
};

// the bytes are made once; they are encoded to base64 on every request (as NBomber and Gatling do)
const users = Array.from({ length: USERS_PER_REQUEST }, (_, i) => ({
    id: i + 1,
    name: `User ${i + 1}`,
    email: `user${i + 1}@example.com`,
    data: randomBytes(USER_DATA_SIZE),
}));

function randomBytes(size) {
    const bytes = new Uint8Array(size);
    for (let i = 0; i < size; i++) bytes[i] = Math.floor(Math.random() * 256);
    return bytes.buffer;
}

function usersJson() {
    return JSON.stringify(users.map((u) => ({
        id: u.id,
        name: u.name,
        email: u.email,
        data: u.data.byteLength > 0 ? encoding.b64encode(u.data) : '',
    })));
}

// gzip is used only when TargetApi runs with --gzip=true; k6 decompresses the response body
const postHeaders = { 'Content-Type': 'application/json', 'Accept-Encoding': 'gzip' };
const getHeaders = { 'Accept-Encoding': 'gzip' };

export default function () {
    // each VU always sends to the same host: VU number modulo the number of hosts
    // (idInTest starts at 1)
    const baseUrl = BASE_URLS[(exec.vu.idInTest - 1) % BASE_URLS.length];

    group('post_users', function () {
        const payload = usersJson();
        const res = http.post(`${baseUrl}/api/users`, payload, { headers: postHeaders });
        check(res, { 'POST status 200': (r) => r.status === 200 });
    });

    group('get_users', function () {
        const res = http.get(`${baseUrl}/api/users`, { headers: getHeaders });
        check(res, {
            'GET status 200': (r) => r.status === 200,
            // deserializes the full response body and decodes the base64 data field
            'GET 20 users decoded': (r) => {
                if (r.status !== 200) return false;
                const decoded = r.json().map((u) => ({
                    id: u.id,
                    name: u.name,
                    email: u.email,
                    data: u.data ? encoding.b64decode(u.data) : new ArrayBuffer(0),
                }));
                return decoded.length === USERS_PER_REQUEST;
            },
        });
    });
}