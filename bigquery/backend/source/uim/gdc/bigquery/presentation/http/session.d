module uim.gdc.bigquery.presentation.http.session;

import vibe.http.common : Cookie;
import vibe.http.server : HTTPServerRequest, HTTPServerResponse;

private enum cookieName = "gdc_bigquery_session";

string sessionToken(HTTPServerRequest request) @safe {
    return request.cookies.get(cookieName, "");
}

/// The cookie is shared by the web pages and the OpenUI5 application. Without a token it is deleted.
void setSessionCookie(HTTPServerResponse response, string token, bool secure) @safe {
    auto cookie = response.setCookie(cookieName, token, "/");
    cookie.httpOnly = true;
    cookie.secure = secure;
    cookie.sameSite = Cookie.SameSite.strict;
}
