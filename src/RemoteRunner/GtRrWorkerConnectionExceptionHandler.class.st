Class {
	#name : #GtRrWorkerConnectionExceptionHandler,
	#superclass : #PharoLinkConnectionExceptionHandler,
	#instVars : [
		'worker'
	],
	#category : #'RemoteRunner-Worker'
}

{ #category : #accessing }
GtRrWorkerConnectionExceptionHandler >> handleExceptionsDuring: aBlock for: msgBroker [
	"Sockets signal SocketError instead of PrimitiveFailed in Pharo 11, 
	MessagePack doesn't catch the socket closing, which means that nil can be returned, instead of a character, triggering a MNU.
	NetworkError is a superclass of ConnectionClosed."
	aBlock on: (ExceptionSet
				withClassNames: #(#PrimitiveFailed #SocketError #NetworkError #MessageNotUnderstood))
		do: 
			[:ex |
			"Announce that we're exiting"
			(GtRrWorkerOperationShutdownAnnouncement new)
				reason: 'Connection Closed';
				emit.
			GtRrProcessRegistry forkNamed: 'GtRrWorker connection closed stop'
				do: [worker stopAndQuit: 'Connection Closed']]
]

{ #category : #accessing }
GtRrWorkerConnectionExceptionHandler >> worker [
	^ worker
]

{ #category : #accessing }
GtRrWorkerConnectionExceptionHandler >> worker: anObject [
	worker := anObject
]
