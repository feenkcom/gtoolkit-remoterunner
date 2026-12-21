Class {
	#name : #GtRrRpcRequestMessage,
	#superclass : #GtRrRpcMessage,
	#instVars : [
		'evaluationMessage',
		'responseQueue'
	],
	#classVars : [
		'WorkerConfiguration'
	],
	#category : #'RemoteRunner-Model'
}

{ #category : #private }
GtRrRpcRequestMessage >> asyncWorkerConfiguration [
	"Answer the configuration used to evaluate RPC requests.
	Requests run in their own group so that blocking RPCs can't starve the image's Unspecified futures."

	^ WorkerConfiguration
		ifNil: [ WorkerConfiguration := AsyncFutureExecutionConfiguration new
					customGroup: #GtRrRpcRequestProcessor;
					maxAmountOfWorkers: 10;
					defaultPriority ]
]

{ #category : #accessing }
GtRrRpcRequestMessage >> evaluationMessage [
	^ evaluationMessage
]

{ #category : #accessing }
GtRrRpcRequestMessage >> evaluationMessage: anObject [
	evaluationMessage := anObject
]

{ #category : #'as yet unclassified' }
GtRrRpcRequestMessage >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		print: rpcId;
		<< ', eval=';
		print: evaluationMessage;
		<< ', resp=';
		print: responseQueue;
		nextPut: $).
]

{ #category : #processing }
GtRrRpcRequestMessage >> processMq: mqMessage processor: aGtRrProcessor for: anOwner [
	"Process the supplied message for anOwner.
	anOwner (outside of testing) will either be a GtRrWorker or GtRemoteRunner."
	(GtRrProcessRegistry
		registerPromise: (
			[evaluationMessage
				processMq: mqMessage
				processor: aGtRrProcessor
				for: anOwner]
					asAsyncFuture await: self asyncWorkerConfiguration))
			then: 
				[:result |
				aGtRrProcessor sendGtMessage: ((GtRrRpcResponseMessage new)
							rpcId: rpcId;
							result: result)
					to: responseQueue]
			otherwise: 
				[:ex |
				aGtRrProcessor
					sendGtMessage: (GtRrRpcExceptionMessage fromException: ex rpcId: rpcId)
					to: responseQueue]
]

{ #category : #accessing }
GtRrRpcRequestMessage >> responseQueue [
	^ responseQueue
]

{ #category : #accessing }
GtRrRpcRequestMessage >> responseQueue: anObject [
	responseQueue := anObject
]
