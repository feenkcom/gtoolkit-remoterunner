Class {
	#name : #GtRlCheckResultLoggingWorker,
	#superclass : #GtRrWorker,
	#category : #'RemoteRunner-Support'
}

{ #category : #private }
GtRlCheckResultLoggingWorker >> resetLoggers [
	^ self
]

{ #category : #accessing }
GtRlCheckResultLoggingWorker >> stopExampleLogger [
	logger
		ifNotNil: [ logger
				stop;
				close ]
]
