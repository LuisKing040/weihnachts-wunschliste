// Liefert die Supabase-Verbindungsdaten an die Seite und entscheidet serverseitig,
// ob der Aufruf Luis' geheime Ansicht ist. So verlässt das echte Token nie den Server,
// und Luis' Browser bekommt nie Zugriff auf die Reservierungen.
module.exports = (req, res) => {
  const ich = typeof req.query.ich === 'string' ? req.query.ich : '';
  const expected = process.env.LUIS_TOKEN || '';
  const isOwner = expected.length > 0 && ich === expected;

  res.setHeader('Cache-Control', 'no-store');
  res.status(200).json({
    isOwner,
    supabaseUrl: isOwner ? null : (process.env.SUPABASE_URL || null),
    supabaseAnonKey: isOwner ? null : (process.env.SUPABASE_ANON_KEY || null)
  });
};
