/// Joins a repository base URL with a relative media path.
String absoluteMediaUrl(String baseUrl, String path) {
  if (path.startsWith('http://') || path.startsWith('https://')) return path;
  if (baseUrl.isEmpty) return path;
  return path.startsWith('/') ? '$baseUrl$path' : '$baseUrl/$path';
}
