module.exports = function errorHandler(err, req, res, next) { 
  console.error('Unhandled server error:', err); 
  if (res.headersSent) return next(err); 
  return res.status(500).json({ error: 'Internal server error' });
};

//t5ali this function tete9ra lel fichiers lo5rin
//function errorhandler 4 arguments, middleware (function to93od binet el front w el back), doesnt matter the function name,
//but the 4 arguments only, if you put 3 arguments it will be a normal middleware, if you put 4,
//it will be an error handling middleware, and only be called when an error is thrown
//err, error, req, the incoming request, res, the response object, next, the next middleware in the chain
//res.headersSent means: “Have we already started sending the response to the client?”
//if no response has been sent, send one